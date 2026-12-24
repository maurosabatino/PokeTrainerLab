import Foundation
import PokeTrainerLabDomain

/// Default `CardDataSource` implementation backed by the TCGDex public REST API.
///
/// Single-language by design: each call fetches one language. To populate
/// the canonical identity fields (`deckLimitID`, `functionalCardID`, etc.) the
/// English copy of every card is fetched in parallel with the requested
/// localised copy and the two are zipped at the mapper boundary. The
/// Japanese catalog is separate (its sets do not exist in English), so
/// for Japanese the Japanese copy itself is canonical. That keeps
/// the per-language API simple while guaranteeing canonical identity
/// correctness, which is what enables ownership-per-language but
/// validation-per-deck-limit.
///
/// Detail failures (series/set/card) are aggregated into the returned
/// `SyncFetchOutcome.coverage` and logged: a partial result is returned as
/// partial, never silently presented as complete. Only a missing top-level
/// list/detail or cancellation throws.
public actor TCGDexCardDataSource: CardDataSource, CardPricingDataSource, CardDataSourceDownloadProgressReporting {
    public static let productionBaseURL = URL(string: "https://api.tcgdex.net/v2") ?? URL(fileURLWithPath: "/")

    public let providerID: CardSourceProvider = .tcgDex

    private let httpClient: HTTPDataClient
    private let endpointBuilder: TCGDexEndpointBuilder
    private let decoder: JSONDecoder
    private let detailFetcher: TCGDexDetailFetcher
    private let logger: AppLogger?
    private var pricingBySetAndLanguage: [String: [CardPricing]] = [:]
    private var metadataCatalogByLanguage: [String: TCGDexMetadataCatalog] = [:]

    public init(
        httpClient: HTTPDataClient = URLSessionHTTPDataClient(),
        baseURL: URL? = nil,
        maxConcurrentFetches: Int = 6,
        gate: DownloadConcurrencyGate = DownloadConcurrencyGate(),
        logger: AppLogger? = nil
    ) {
        self.httpClient = httpClient
        endpointBuilder = TCGDexEndpointBuilder(baseURL: baseURL ?? Self.productionBaseURL)
        detailFetcher = TCGDexDetailFetcher(
            httpClient: httpClient,
            endpointBuilder: endpointBuilder,
            maxConcurrentFetches: max(1, maxConcurrentFetches),
            gate: gate
        )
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
                missingFailures.append(TCGDexDetailFetcher.noEndpointFailure(
                    id: entry.id, setCode: entry.id, scope: .sets, language: language
                ))
            }
        }
        let batch: DetailBatch<TCGDexSetDetailDTO> = try await detailFetcher.fetch(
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
                missingFailures.append(TCGDexDetailFetcher.noEndpointFailure(
                    id: series.id, setCode: nil, scope: .series, language: language
                ))
            }
        }
        let batch: DetailBatch<TCGDexSeriesDetailDTO> = try await detailFetcher.fetch(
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
        // 1. Canonical set detail — authoritative card ID list + set data.
        //    English for the international catalog, so identity fields
        //    (deckLimitID, functionalCardID) stay stable across languages;
        //    Japanese for the separate Japanese catalog, whose sets
        //    (e.g. SV1V) do not exist in English at all.
        let canonical = canonicalLanguage(for: language)
        let englishSet = try await setDetail(setCode: setCode, language: canonical)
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
        let totalRequests = cardIDs.count * (language == canonical ? 1 : 2)
        let englishCount = cardIDs.count
        let englishBatch = try await detailFetcher.fetchCardDetails(
            cardIDs: cardIDs, setCode: setCode, language: canonical
        ) { completed in
            onProgress?(completed, totalRequests)
        }

        // 3. Per-card localized details (see `localizedDetails`).
        let localized = try await localizedDetails(LocalizedRequest(
            cardIDs: cardIDs, setCode: setCode, language: language,
            canonicalLanguage: canonical,
            englishValues: englishBatch.values,
            progress: ProgressContext(englishCount: englishCount, totalRequests: totalRequests, onProgress: onProgress)
        ))
        let localizedDetails = localized.details
        var coverage = localized.coverage

        // 4. Zip and map. Missing English detail drops the card (no canonical
        //    identity) and is counted in the cards coverage below.
        let mapped = mappedCards(CardMappingBatch(
            cardIDs: cardIDs,
            englishDetails: englishBatch.values,
            localizedDetails: localizedDetails,
            language: language,
            setCode: setCode,
            setAbbreviation: setAbbreviation
        ))
        let cards = mapped.cards
        let mappingFailures = mapped.failures
        let cardsCoverage = SyncCoverage(
            scope: .cards,
            language: language,
            setCode: setCode,
            expectedCount: cardIDs.count,
            obtainedCount: mapped.obtainedCount,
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

        let cardIDs = try await fetchCanonicalCardIDs(setCode: setCode, language: language)
        let batch = try await detailFetcher.fetchCardDetails(
            cardIDs: cardIDs, setCode: setCode, language: canonicalLanguage(for: language)
        )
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

    /// Canonical identity language: English for the international
    /// catalog, Japanese for the separate Japanese catalog.
    private func canonicalLanguage(for language: CardLanguage) -> CardLanguage {
        language == .japanese ? .japanese : .english
    }

    private func fetchCanonicalCardIDs(setCode: String, language: CardLanguage) async throws -> [String] {
        let set = try await setDetail(setCode: setCode, language: canonicalLanguage(for: language))
        return (set.cards ?? []).compactMap { $0.id?.nonEmptyOrNil }
    }

    /// Canonical set detail: authoritative card ID list + set data.
    private func setDetail(setCode: String, language: CardLanguage) async throws -> TCGDexSetDetailDTO {
        guard let url = endpointBuilder.setDetailURL(language: language, setCode: setCode) else {
            throw CardDataSourceError.unsupportedLanguage(language)
        }
        let data = try await httpClient.data(from: url)
        do {
            return try decoder.decode(TCGDexSetDetailDTO.self, from: data)
        } catch {
            throw CardDataSourceError.malformedResponse(
                detail: "set detail \(setCode) \(language.identifier): \(error.localizedDescription)"
            )
        }
    }

    /// Typed input for `mappedCards`: one named value instead of six parameters.
    private struct CardMappingBatch {
        let cardIDs: [String]
        let englishDetails: [String: TCGDexCardDetailDTO]
        let localizedDetails: [String: TCGDexCardDetailDTO]
        let language: CardLanguage
        let setCode: String
        let setAbbreviation: String
    }

    private struct ProgressContext {
        let englishCount: Int
        let totalRequests: Int
        let onProgress: (@Sendable (Int, Int) -> Void)?
    }

    private struct LocalizedRequest {
        let cardIDs: [String]
        let setCode: String
        let language: CardLanguage
        let canonicalLanguage: CardLanguage
        let englishValues: [String: TCGDexCardDetailDTO]
        let progress: ProgressContext
    }

    private struct LocalizedOutcome {
        let details: [String: TCGDexCardDetailDTO]
        let coverage: [SyncCoverage]
    }

    /// Player-visible content: localized name, language-scoped image URL,
    /// localized attack/ability text, localized rarity. For English, reuse
    /// what was already fetched (no extra requests). A genuine missing
    /// translation (404) falls back to English and is best-effort partial;
    /// any other failure is required partial, so the set stays retryable
    /// instead of being checkpointed as complete.
    private func localizedDetails(_ request: LocalizedRequest) async throws -> LocalizedOutcome {
        if request.language == request.canonicalLanguage {
            return LocalizedOutcome(details: request.englishValues, coverage: [])
        }
        let progress = request.progress
        let batch = try await detailFetcher.fetchCardDetails(
            cardIDs: request.cardIDs, setCode: request.setCode, language: request.language
        ) { completed in
            progress.onProgress?(progress.englishCount + completed, progress.totalRequests)
        }
        let onlyMissingTranslations = batch.failures.allSatisfy { $0.kind == .notFound }
        let coverage = SyncCoverage(
            scope: .localizedCards,
            language: request.language,
            setCode: request.setCode,
            expectedCount: request.cardIDs.count,
            obtainedCount: batch.values.count,
            failures: batch.failures,
            requirement: onlyMissingTranslations ? .bestEffort : .required
        )
        logPartial(coverage)
        return LocalizedOutcome(details: batch.values, coverage: [coverage])
    }

    private func mappedCards(
        _ batch: CardMappingBatch
    ) -> (cards: [PokemonCard], failures: [SyncDetailFailure], obtainedCount: Int) {
        var cards: [PokemonCard] = []
        var obtainedCount = 0
        var failures: [SyncDetailFailure] = []
        for cardID in batch.cardIDs {
            guard let english = batch.englishDetails[cardID] else { continue }
            let localized = batch.localizedDetails[cardID] ?? english
            let variants = TCGDexMapper.mapCards(
                englishDetail: english,
                localizedDetail: localized,
                language: batch.language,
                fallbackSetCode: batch.setCode,
                fallbackSetAbbreviation: batch.setAbbreviation
            )
            guard !variants.isEmpty else {
                failures.append(SyncDetailFailure(
                    scope: .cards, language: batch.language, setCode: batch.setCode, itemID: cardID,
                    kind: .malformed, message: "Card detail could not be mapped for \(cardID)"
                ))
                continue
            }
            // Coverage counts base cards, not variant rows: exploded
            // variants must not mask a missing card.
            obtainedCount += 1
            cards.append(contentsOf: variants)
        }
        return (cards, failures, obtainedCount)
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
