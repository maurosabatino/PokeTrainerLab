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
struct TCGDexDetailFetcher {
    let httpClient: HTTPDataClient
    let endpointBuilder: TCGDexEndpointBuilder
    let maxConcurrentFetches: Int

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
        var cursor = 0
        var completed = failures.count
        if completed > 0 { onProgress?(completed) }
        while cursor < requests.count {
            try Task.checkCancellation()
            let end = min(cursor + maxConcurrentFetches, requests.count)
            let chunk = Array(requests[cursor ..< end])
            try await withThrowingTaskGroup(of: (String, DTO?, SyncDetailFailure?).self) { group in
                for request in chunk {
                    group.addTask {
                        try await Self.fetchOne(request, client: client, scope: scope, language: language)
                    }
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
                }
            }
            cursor = end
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
        scope: SyncCoverageScope,
        language: CardLanguage
    ) async throws -> (String, DTO?, SyncDetailFailure?) {
        do {
            let data = try await client.data(from: request.url)
            let decoded = try JSONDecoder().decode(DTO.self, from: data)
            guard decoded.detailID == request.id else {
                throw CardDataSourceError.malformedResponse(
                    detail: "Detail identity mismatch for \(request.id)"
                )
            }
            return (request.id, decoded, nil)
        } catch {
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
