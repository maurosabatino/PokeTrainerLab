import Foundation
import PokeTrainerLabDomain

/// Default `CardDataSource` implementation backed by the TCGDex public REST API.
///
/// Single-language by design: each call fetches one language. To populate
/// the canonical identity fields (`deckLimitID`, `functionalCardID`, etc.) the
/// English copy of every card is fetched in parallel with the requested
/// localised copy and the two are zipped at the mapper boundary. That keeps
/// the per-language API simple while guaranteeing canonical identity
/// correctness, which is what enables ownership-per-language but
/// validation-per-deck-limit.
///
/// Detail failures (series/set/card) are aggregated into the returned
/// `SyncFetchOutcome.coverage` and logged: a partial result is returned as
/// partial, never silently presented as complete. Only a missing top-level
/// list/detail or cancellation throws.
public actor TCGDexCardDataSource: CardDataSource, CardPricingDataSource, CardDataSourceDownloadProgressReporting {
    public static let productionBaseURL = URL(string: "https://api.tcgdex.net/v2")!

    public let providerID: CardSourceProvider = .tcgDex

    private let httpClient: HTTPDataClient
    private let endpointBuilder: TCGDexEndpointBuilder
    private let decoder: JSONDecoder
    private let maxConcurrentFetches: Int
    private let logger: AppLogger?
    private var pricingBySetAndLanguage: [String: [CardPricing]] = [:]
    private var metadataCatalogByLanguage: [String: TCGDexMetadataCatalog] = [:]

    public init(
        httpClient: HTTPDataClient = URLSessionHTTPDataClient(),
        baseURL: URL? = nil,
        maxConcurrentFetches: Int = 6,
        logger: AppLogger? = nil
    ) {
        self.httpClient = httpClient
        endpointBuilder = TCGDexEndpointBuilder(baseURL: baseURL ?? Self.productionBaseURL)
        self.maxConcurrentFetches = max(1, maxConcurrentFetches)
        self.logger = logger
        decoder = JSONDecoder()
    }

    public func fetchSeries(language: CardLanguage) async throws -> SyncFetchOutcome<[Series]> {
        let catalog = try await metadataCatalog(language: language)
        return SyncFetchOutcome(value: catalog.series, coverage: [catalog.seriesCoverage])
    }

    public func fetchSets(language: CardLanguage) async throws -> SyncFetchOutcome<[CardSet]> {
        let catalog = try await metadataCatalog(language: language)
        let entries = catalog.setEntries

        // Fetch each set detail in parallel (capped) so we get abbreviation,
        // legal flags, releaseDate and accurate counts — all absent in the list.
        // A failed detail falls back to the list entry for display, but the
        // gap is reported in coverage instead of disappearing.
        var requests: [DetailRequest] = []
        var missingFailures: [SyncDetailFailure] = []
        for entry in entries {
            if let url = endpointBuilder.setDetailURL(language: language, setCode: entry.id) {
                requests.append(DetailRequest(id: entry.id, url: url, setCode: entry.id))
            } else {
                missingFailures.append(noEndpointFailure(
                    id: entry.id, setCode: entry.id, scope: .sets, language: language
                ))
            }
        }
        let batch: DetailBatch<TCGDexSetDetailDTO> = try await fetchDetails(
            requests: requests,
            initialFailures: missingFailures,
            scope: .sets,
            language: language
        )
        let sets = entries.enumerated().map { index, entry in
            if let detail = batch.values[entry.id] {
                return TCGDexMapper.mapSetFromDetail(detail, language: language, sortOrder: index, fallbackID: entry.id)
            }
            return TCGDexMapper.mapSet(entry, language: language, sortOrder: index)
        }
        let setsCoverage = SyncCoverage(
            scope: .sets,
            language: language,
            expectedCount: entries.count,
            obtainedCount: batch.values.count,
            failures: batch.failures
        )
        logPartial(setsCoverage)
        return SyncFetchOutcome(value: sets, coverage: [catalog.seriesCoverage, setsCoverage])
    }

    private func metadataCatalog(language: CardLanguage) async throws -> TCGDexMetadataCatalog {
        if let cached = metadataCatalogByLanguage[language.identifier] {
            return cached
        }
        guard let url = endpointBuilder.seriesListURL(language: language) else {
            throw CardDataSourceError.unsupportedLanguage(language)
        }
        let data = try await httpClient.data(from: url)
        let list: [TCGDexSeriesDTO]
        do {
            list = try decoder.decode([TCGDexSeriesDTO].self, from: data)
        } catch {
            throw CardDataSourceError.malformedResponse(
                detail: "series list (\(language.identifier)): \(error.localizedDescription)"
            )
        }
        var requests: [DetailRequest] = []
        var missingFailures: [SyncDetailFailure] = []
        for series in list {
            if let url = endpointBuilder.seriesDetailURL(language: language, seriesID: series.id) {
                requests.append(DetailRequest(id: series.id, url: url, setCode: nil))
            } else {
                missingFailures.append(noEndpointFailure(
                    id: series.id, setCode: nil, scope: .series, language: language
                ))
            }
        }
        let batch: DetailBatch<TCGDexSeriesDetailDTO> = try await fetchDetails(
            requests: requests,
            initialFailures: missingFailures,
            scope: .series,
            language: language
        )
        var setEntries: [TCGDexSetListEntryDTO] = []
        var setCountsBySeriesID: [String: Int] = [:]
        for series in list {
            let sets = batch.values[series.id]?.sets ?? []
            setCountsBySeriesID[series.id] = sets.count
            setEntries.append(contentsOf: sets)
        }
        let seriesCoverage = SyncCoverage(
            scope: .series,
            language: language,
            expectedCount: list.count,
            obtainedCount: batch.values.count,
            failures: batch.failures
        )
        logPartial(seriesCoverage)
        let catalog = TCGDexMetadataCatalog(
            series: TCGDexMapper.mapSeries(dtos: list, setCountsBySeriesID: setCountsBySeriesID),
            setEntries: setEntries,
            seriesCoverage: seriesCoverage
        )
        // Never cache a partial catalog: the next sync must retry the failed
        // series details instead of re-reporting (or hiding) the same gap.
        if !seriesCoverage.isPartial {
            metadataCatalogByLanguage[language.identifier] = catalog
        }
        return catalog
    }

    public func fetchCards(
        setCode: String, language: CardLanguage
    ) async throws -> SyncFetchOutcome<[PokemonCard]> {
        try await fetchCards(setCode: setCode, language: language, onProgress: nil)
    }

    public func fetchCards(
        setCode: String, language: CardLanguage,
        onProgress: (@Sendable (Int, Int) -> Void)?
    ) async throws -> SyncFetchOutcome<[PokemonCard]> {
        try Task.checkCancellation()
        // 1. English set detail — authoritative card ID list + canonical set data.
        //    Always English so identity fields (deckLimitID, functionalCardID) stay
        //    stable regardless of the requested language.
        guard let englishSetURL = endpointBuilder.setDetailURL(language: .english, setCode: setCode) else {
            throw CardDataSourceError.unsupportedLanguage(.english)
        }
        let englishSetData = try await httpClient.data(from: englishSetURL)
        let englishSet: TCGDexSetDetailDTO
        do {
            englishSet = try decoder.decode(TCGDexSetDetailDTO.self, from: englishSetData)
        } catch {
            throw CardDataSourceError.malformedResponse(
                detail: "set detail \(setCode) en: \(error.localizedDescription)"
            )
        }
        let cardIDs = (englishSet.cards ?? []).compactMap { $0.id?.nonEmptyOrNil }
        guard !cardIDs.isEmpty else {
            if max(englishSet.cardCount?.official ?? 0, englishSet.cardCount?.total ?? 0) > 0 {
                throw CardDataSourceError.malformedResponse(detail: "Missing card list for \(setCode)")
            }
            let coverage = SyncCoverage.complete(scope: .cards, language: language, setCode: setCode, count: 0)
            return SyncFetchOutcome(value: [], coverage: [coverage])
        }
        let setAbbreviation = englishSet.abbreviation?.official?.nonEmptyOrNil ?? setCode.uppercased()

        // 2. Per-card English details — cardType, regulation mark, attacks (canonical).
        //    Failures are aggregated: obtained cards are returned as an explicit
        //    partial result so the caller can persist them without marking the
        //    set complete.
        let totalRequests = cardIDs.count * (language == .english ? 1 : 2)
        let englishCount = cardIDs.count
        let englishBatch = try await fetchCardDetails(cardIDs: cardIDs, setCode: setCode, language: .english) { completed in
            onProgress?(completed, totalRequests)
        }

        // 3. Per-card localized details — player-visible content: localized name,
        //    language-scoped image URL, localized attack/ability text, localized rarity.
        //    For English, reuse what we already fetched (no extra requests).
        //    A genuine missing translation (404) falls back to English and is
        //    best-effort partial; any other failure is required partial, so the
        //    set stays retryable instead of being checkpointed as complete.
        var coverage: [SyncCoverage] = []
        let localizedDetails: [String: TCGDexCardDetailDTO]
        if language == .english {
            localizedDetails = englishBatch.values
        } else {
            let localizedBatch = try await fetchCardDetails(cardIDs: cardIDs, setCode: setCode, language: language) { completed in
                onProgress?(englishCount + completed, totalRequests)
            }
            localizedDetails = localizedBatch.values
            let onlyMissingTranslations = localizedBatch.failures.allSatisfy { $0.kind == .notFound }
            let localizedCoverage = SyncCoverage(
                scope: .localizedCards,
                language: language,
                setCode: setCode,
                expectedCount: cardIDs.count,
                obtainedCount: localizedBatch.values.count,
                failures: localizedBatch.failures,
                requirement: onlyMissingTranslations ? .bestEffort : .required
            )
            logPartial(localizedCoverage)
            coverage.append(localizedCoverage)
        }

        // 4. Zip and map. Missing English detail drops the card (no canonical
        //    identity) and is counted in the cards coverage below.
        var cards: [PokemonCard] = []
        var mappingFailures: [SyncDetailFailure] = []
        for cardID in cardIDs {
            guard let english = englishBatch.values[cardID] else { continue }
            let localized = localizedDetails[cardID] ?? english
            guard let card = TCGDexMapper.mapCard(
                englishDetail: english,
                localizedDetail: localized,
                language: language,
                fallbackSetCode: setCode,
                fallbackSetAbbreviation: setAbbreviation
            ) else {
                mappingFailures.append(SyncDetailFailure(
                    scope: .cards, language: language, setCode: setCode, itemID: cardID,
                    kind: .malformed, message: "Card detail could not be mapped for \(cardID)"
                ))
                continue
            }
            cards.append(card)
        }
        let cardsCoverage = SyncCoverage(
            scope: .cards,
            language: language,
            setCode: setCode,
            expectedCount: cardIDs.count,
            obtainedCount: cards.count,
            failures: (englishBatch.failures + mappingFailures).sorted { $0.itemID < $1.itemID }
        )
        logPartial(cardsCoverage)
        coverage.insert(cardsCoverage, at: 0)
        pricingBySetAndLanguage[pricingCacheKey(setCode: setCode, language: language)] = cardIDs.compactMap { cardID in
            guard let english = englishBatch.values[cardID] else { return nil }
            return TCGDexMapper.mapPricing(englishDetail: english, language: language)
        }
        return SyncFetchOutcome(value: cards, coverage: coverage)
    }

    public func fetchPricing(setCode: String, language: CardLanguage) async throws -> [CardPricing] {
        let cacheKey = pricingCacheKey(setCode: setCode, language: language)
        if let cached = pricingBySetAndLanguage[cacheKey] {
            return cached
        }

        let cardIDs = try await fetchEnglishCardIDs(setCode: setCode)
        let batch = try await fetchCardDetails(cardIDs: cardIDs, setCode: setCode, language: .english)
        guard batch.failures.isEmpty else {
            // Pricing has no coverage channel of its own: surface the gap as a
            // throw so the orchestrator logs/records it as best-effort partial
            // instead of caching silently incomplete pricing.
            let ids = batch.failures.map(\.itemID).joined(separator: ", ")
            logger?.warning("Partial pricing details for \(setCode): \(batch.values.count)/\(cardIDs.count) (\(ids))")
            throw CardDataSourceError.transport(
                message: "Incomplete pricing details for \(setCode): \(batch.values.count)/\(cardIDs.count)"
            )
        }
        let pricing = cardIDs.compactMap { cardID -> CardPricing? in
            guard let english = batch.values[cardID] else { return nil }
            return TCGDexMapper.mapPricing(englishDetail: english, language: language)
        }
        pricingBySetAndLanguage[cacheKey] = pricing
        return pricing
    }

    // MARK: - Private

    private func fetchEnglishCardIDs(setCode: String) async throws -> [String] {
        guard let englishSetURL = endpointBuilder.setDetailURL(language: .english, setCode: setCode) else {
            throw CardDataSourceError.unsupportedLanguage(.english)
        }
        let englishSetData = try await httpClient.data(from: englishSetURL)
        do {
            let englishSet = try decoder.decode(TCGDexSetDetailDTO.self, from: englishSetData)
            return (englishSet.cards ?? []).compactMap { $0.id?.nonEmptyOrNil }
        } catch {
            throw CardDataSourceError.malformedResponse(
                detail: "set detail \(setCode) en: \(error.localizedDescription)"
            )
        }
    }

    private func pricingCacheKey(setCode: String, language: CardLanguage) -> String {
        "\(setCode)|\(language.identifier)"
    }

    private func logPartial(_ coverage: SyncCoverage) {
        guard coverage.isPartial else { return }
        let set = coverage.setCode.map { " set=\($0)" } ?? ""
        let ids = coverage.failures.prefix(20).map(\.itemID).joined(separator: ", ")
        logger?.warning(
            "Partial TCGDex sync scope=\(coverage.scope.rawValue) language=\(coverage.language.identifier)\(set) "
                + "obtained=\(coverage.obtainedCount)/\(coverage.expectedCount) failures=[\(ids)]"
        )
    }

    private func fetchCardDetails(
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
                missingFailures.append(noEndpointFailure(
                    id: cardID, setCode: setCode, scope: scope, language: language
                ))
            }
        }
        return try await fetchDetails(
            requests: requests,
            initialFailures: missingFailures,
            scope: scope,
            language: language,
            onProgress: onProgress
        )
    }

    private func noEndpointFailure(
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

    /// Fetches one detail payload per request with capped concurrency,
    /// aggregating every failure instead of dropping it. Requests carry
    /// already-resolved typed data (id, url, setCode); a payload whose
    /// identity does not match the requested id is a malformed failure.
    /// Cancellation still throws.
    private func fetchDetails<DTO: TCGDexDetailDTO>(
        requests: [DetailRequest],
        initialFailures: [SyncDetailFailure] = [],
        scope: SyncCoverageScope,
        language: CardLanguage,
        onProgress: (@Sendable (Int) -> Void)? = nil
    ) async throws -> DetailBatch<DTO> {
        var values: [String: DTO] = [:]
        var failures = initialFailures
        let chunkSize = maxConcurrentFetches
        let client = httpClient
        let decoder = decoder
        var cursor = 0
        var completed = failures.count
        if completed > 0 { onProgress?(completed) }
        while cursor < requests.count {
            try Task.checkCancellation()
            let end = min(cursor + chunkSize, requests.count)
            let chunk = Array(requests[cursor ..< end])
            try await withThrowingTaskGroup(of: (String, DTO?, SyncDetailFailure?).self) { group in
                for request in chunk {
                    group.addTask {
                        do {
                            let data = try await client.data(from: request.url)
                            let decoded = try decoder.decode(DTO.self, from: data)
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
                                itemID: request.id, kind: Self.failureKind(for: error),
                                message: String(describing: error)
                            )
                            return (request.id, nil, failure)
                        }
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

/// One detail fetch, fully resolved by the caller: typed data instead of
/// closures parameterizing the fetch logic.
private struct DetailRequest: Sendable {
    let id: String
    let url: URL
    let setCode: String?
}

/// Detail payloads carry their own identity, checked against the request.
private protocol TCGDexDetailDTO: Decodable, Sendable {
    var detailID: String? { get }
}

extension TCGDexSeriesDetailDTO: TCGDexDetailDTO {
    var detailID: String? { id }
}

extension TCGDexSetDetailDTO: TCGDexDetailDTO {
    var detailID: String? { id }
}

extension TCGDexCardDetailDTO: TCGDexDetailDTO {
    var detailID: String? { id }
}

private struct DetailBatch<DTO> {
    let values: [String: DTO]
    let failures: [SyncDetailFailure]
}

private extension String {
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct TCGDexMetadataCatalog {
    let series: [Series]
    let setEntries: [TCGDexSetListEntryDTO]
    let seriesCoverage: SyncCoverage
}
