import Foundation
import PokeTrainerLabDomain

/// One detail fetch, fully resolved by the caller: typed data instead of
/// closures parameterizing the fetch logic.
struct DetailRequest: Sendable {
    let id: String
    let url: URL
    let setCode: String?
}

struct DetailBatch<DTO> {
    let values: [String: DTO]
    let failures: [SyncDetailFailure]
}

/// Fetches detail payloads (series/set/card) with capped concurrency,
/// aggregating every failure instead of dropping it. Extracted from
/// `TCGDexCardDataSource` so the actor stays focused on orchestration and
/// caching; this type is stateless apart from its injected client.
///
/// Concurrency is a sliding window, not closed chunks (performance
/// audit 2026-12-19): a slow detail no longer stalls the rest of its
/// chunk, the next request starts as soon as any slot frees. The
/// window bounds how many tasks one batch enqueues (backpressure —
/// results are consumed as they land, never one task per request for
/// a whole set), and the shared `DownloadConcurrencyGate` bounds how
/// many downloads actually run across concurrent batches and the
/// image pipeline, whose windows used to sum.
struct TCGDexDetailFetcher {
    let httpClient: HTTPDataClient
    let endpointBuilder: TCGDexEndpointBuilder
    let maxConcurrentFetches: Int
    let gate: DownloadConcurrencyGate

    static func noEndpointFailure(
        id: String,
        setCode: String?,
        scope: SyncCoverageScope,
        language: CardLanguage
    ) -> SyncDetailFailure {
        SyncDetailFailure(
            scope: scope, language: language, setCode: setCode, itemID: id,
            kind: .unknown, message: "No detail endpoint for \(id) in \(language.identifier)"
        )
    }

    /// Fetches one detail payload per request. A payload whose identity does
    /// not match the requested id is a malformed failure. Cancellation throws.
    func fetch<DTO: TCGDexDetailDTO>(
        requests: [DetailRequest],
        initialFailures: [SyncDetailFailure] = [],
        scope: SyncCoverageScope,
        language: CardLanguage,
        onProgress: (@Sendable (Int) -> Void)? = nil
    ) async throws -> DetailBatch<DTO> {
        var values: [String: DTO] = [:]
        var failures = initialFailures
        let client = httpClient
        let downloadGate = gate
        var completed = failures.count
        if completed > 0 { onProgress?(completed) }
        // Sliding window: seed `maxConcurrentFetches` tasks, then start
        // one replacement per landed result. Progress counts landed
        // results exactly as the chunked version did. Cancellation
        // propagates out of the group (children throw, queued gate
        // waiters are removed by the gate), so no replacement is
        // started for a cancelled batch and no permit leaks. Values
        // are retained per batch because the caller zips English and
        // localized details before mapping; that is bounded by one
        // set/series list, while in-flight payloads are bounded by
        // the window.
        try await withThrowingTaskGroup(of: (String, DTO?, SyncDetailFailure?).self) { group in
            var nextIndex = 0
            func enqueueNext(group: inout ThrowingTaskGroup<(String, DTO?, SyncDetailFailure?), Error>) {
                guard nextIndex < requests.count else { return }
                let request = requests[nextIndex]
                nextIndex += 1
                group.addTask {
                    try await Self.fetchOne(request, client: client, gate: downloadGate, scope: scope, language: language)
                }
            }
            for _ in 0 ..< min(max(1, maxConcurrentFetches), requests.count) {
                enqueueNext(group: &group)
            }
            for try await (itemID, dto, failure) in group {
                if let dto {
                    values[itemID] = dto
                }
                if let failure {
                    failures.append(failure)
                }
                completed += 1
                onProgress?(completed)
                try Task.checkCancellation()
                enqueueNext(group: &group)
            }
        }
        return DetailBatch(values: values, failures: failures.sorted { $0.itemID < $1.itemID })
    }

    func fetchCardDetails(
        cardIDs: [String],
        setCode: String,
        language: CardLanguage,
        onProgress: (@Sendable (Int) -> Void)? = nil
    ) async throws -> DetailBatch<TCGDexCardDetailDTO> {
        let scope: SyncCoverageScope = language == .english ? .cards : .localizedCards
        var requests: [DetailRequest] = []
        var missingFailures: [SyncDetailFailure] = []
        for cardID in cardIDs {
            if let url = endpointBuilder.cardDetailURL(language: language, cardID: cardID) {
                requests.append(DetailRequest(id: cardID, url: url, setCode: setCode))
            } else {
                missingFailures.append(Self.noEndpointFailure(
                    id: cardID, setCode: setCode, scope: scope, language: language
                ))
            }
        }
        return try await fetch(
            requests: requests,
            initialFailures: missingFailures,
            scope: scope,
            language: language,
            onProgress: onProgress
        )
    }

    private static func fetchOne<DTO: TCGDexDetailDTO>(
        _ request: DetailRequest,
        client: HTTPDataClient,
        gate: DownloadConcurrencyGate,
        scope: SyncCoverageScope,
        language: CardLanguage
    ) async throws -> (String, DTO?, SyncDetailFailure?) {
        // The permit covers the network fetch only: decoding after the
        // release lets the next download start while this payload is
        // parsed, and a cancelled waiter never reaches the client.
        // `acquire` only throws `CancellationError`.
        try await gate.acquire(priority: .standard)
        let data: Data
        do {
            data = try await client.data(from: request.url)
        } catch {
            await gate.release()
            return try failureOutcome(for: error, request: request, scope: scope, language: language)
        }
        await gate.release()
        do {
            let decoded = try JSONDecoder().decode(DTO.self, from: data)
            guard decoded.detailID == request.id else {
                throw CardDataSourceError.malformedResponse(
                    detail: "Detail identity mismatch for \(request.id)"
                )
            }
            return (request.id, decoded, nil)
        } catch {
            return try failureOutcome(for: error, request: request, scope: scope, language: language)
        }
    }

    /// Cancellation is the one failure that is not aggregated: it
    /// throws so the whole batch stops instead of reporting every
    /// remaining detail as failed.
    private static func failureOutcome<DTO>(
        for error: Error,
        request: DetailRequest,
        scope: SyncCoverageScope,
        language: CardLanguage
    ) throws -> (String, DTO?, SyncDetailFailure?) {
        if Task.isCancelled || error is CancellationError {
            throw CancellationError()
        }
        let failure = SyncDetailFailure(
            scope: scope, language: language, setCode: request.setCode,
            itemID: request.id, kind: failureKind(for: error),
            message: String(describing: error)
        )
        return (request.id, nil, failure)
    }

    private static func failureKind(for error: Error) -> SyncDetailFailure.Kind {
        switch error {
        case let CardDataSourceError.httpStatus(code, _):
            return code == 404 ? .notFound : .transport
        case CardDataSourceError.malformedResponse:
            return .malformed
        case CardDataSourceError.transport:
            return .transport
        case is URLError:
            return .transport
        case is DecodingError:
            return .malformed
        default:
            return .unknown
        }
    }
}
