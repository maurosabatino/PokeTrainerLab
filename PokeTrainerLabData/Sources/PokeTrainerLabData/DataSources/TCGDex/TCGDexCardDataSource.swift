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
public actor TCGDexCardDataSource: CardDataSource, CardPricingDataSource, CardDataSourceDownloadProgressReporting {
    public static let productionBaseURL = URL(string: "https://api.tcgdex.net/v2")!

    public let providerID: CardSourceProvider = .tcgDex

    private let httpClient: HTTPDataClient
    private let endpointBuilder: TCGDexEndpointBuilder
    private let decoder: JSONDecoder
    private let maxConcurrentFetches: Int
    private var pricingBySetAndLanguage: [String: [CardPricing]] = [:]
    private var metadataCatalogByLanguage: [String: TCGDexMetadataCatalog] = [:]

    public init(
        httpClient: HTTPDataClient = URLSessionHTTPDataClient(),
        baseURL: URL? = nil,
        maxConcurrentFetches: Int = 6
    ) {
        self.httpClient = httpClient
        endpointBuilder = TCGDexEndpointBuilder(baseURL: baseURL ?? Self.productionBaseURL)
        self.maxConcurrentFetches = max(1, maxConcurrentFetches)
        decoder = JSONDecoder()
    }

    public func fetchSeries(language: CardLanguage) async throws -> [Series] {
        try await metadataCatalog(language: language).series
    }

    public func fetchSets(language: CardLanguage) async throws -> [CardSet] {
        let catalog = try await metadataCatalog(language: language)
        let entries = catalog.setEntries

        // Fetch each set detail in parallel (capped) so we get abbreviation,
        // legal flags, releaseDate and accurate counts — all absent in the list.
        let details = await fetchSetDetails(
            setIDs: entries.map(\.id),
            language: language
        )

        return entries.enumerated().map { index, entry in
            if let detail = details[entry.id] {
                return TCGDexMapper.mapSetFromDetail(detail, language: language, sortOrder: index, fallbackID: entry.id)
            }
            return TCGDexMapper.mapSet(entry, language: language, sortOrder: index)
        }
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
        let details = await fetchSeriesDetails(seriesIDs: list.map(\.id), language: language)
        var setEntries: [TCGDexSetListEntryDTO] = []
        var setCountsBySeriesID: [String: Int] = [:]
        for series in list {
            let sets = details[series.id]?.sets ?? []
            setCountsBySeriesID[series.id] = sets.count
            setEntries.append(contentsOf: sets)
        }
        let catalog = TCGDexMetadataCatalog(
            series: TCGDexMapper.mapSeries(dtos: list, setCountsBySeriesID: setCountsBySeriesID),
            setEntries: setEntries
        )
        metadataCatalogByLanguage[language.identifier] = catalog
        return catalog
    }

    private func fetchSeriesDetails(
        seriesIDs: [String],
        language: CardLanguage
    ) async -> [String: TCGDexSeriesDetailDTO] {
        let urlPairs = seriesIDs.compactMap { id -> (String, URL)? in
            guard let url = endpointBuilder.seriesDetailURL(language: language, seriesID: id) else { return nil }
            return (id, url)
        }
        guard !urlPairs.isEmpty else { return [:] }
        let chunkSize = maxConcurrentFetches
        let client = httpClient
        let decoder = decoder
        var result: [String: TCGDexSeriesDetailDTO] = [:]
        var cursor = 0
        while cursor < urlPairs.count {
            let end = min(cursor + chunkSize, urlPairs.count)
            let chunk = Array(urlPairs[cursor ..< end])
            await withTaskGroup(of: (String, TCGDexSeriesDetailDTO?).self) { group in
                for (seriesID, url) in chunk {
                    group.addTask {
                        guard let data = try? await client.data(from: url),
                              let dto = try? decoder.decode(TCGDexSeriesDetailDTO.self, from: data)
                        else { return (seriesID, nil) }
                        return (seriesID, dto)
                    }
                }
                for await (seriesID, dto) in group {
                    if let dto {
                        result[seriesID] = dto
                    }
                }
            }
            cursor = end
        }
        return result
    }

    private func fetchSetDetails(
        setIDs: [String],
        language: CardLanguage
    ) async -> [String: TCGDexSetDetailDTO] {
        let urlPairs = setIDs.compactMap { id -> (String, URL)? in
            guard let url = endpointBuilder.setDetailURL(language: language, setCode: id) else { return nil }
            return (id, url)
        }
        guard !urlPairs.isEmpty else { return [:] }
        let chunkSize = maxConcurrentFetches
        let client = httpClient
        let decoder = decoder
        var result: [String: TCGDexSetDetailDTO] = [:]
        var cursor = 0
        while cursor < urlPairs.count {
            let end = min(cursor + chunkSize, urlPairs.count)
            let chunk = Array(urlPairs[cursor ..< end])
            await withTaskGroup(of: (String, TCGDexSetDetailDTO?).self) { group in
                for (setID, url) in chunk {
                    group.addTask {
                        guard let data = try? await client.data(from: url),
                              let dto = try? decoder.decode(TCGDexSetDetailDTO.self, from: data)
                        else { return (setID, nil) }
                        return (setID, dto)
                    }
                }
                for await (setID, dto) in group {
                    if let dto {
                        result[setID] = dto
                    }
                }
            }
            cursor = end
        }
        return result
    }

    public func fetchCards(setCode: String, language: CardLanguage) async throws -> [PokemonCard] {
        try await fetchCards(setCode: setCode, language: language, onProgress: nil)
    }

    public func fetchCards(
        setCode: String, language: CardLanguage,
        onProgress: (@Sendable (Int, Int) -> Void)?
    ) async throws -> [PokemonCard] {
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
            return []
        }
        let setAbbreviation = englishSet.abbreviation?.official?.nonEmptyOrNil ?? setCode.uppercased()

        // 2. Per-card English details — cardType, regulation mark, attacks (canonical).
        let totalRequests = cardIDs.count * (language == .english ? 1 : 2)
        let englishCount = cardIDs.count
        let englishDetails = try await fetchCardDetails(cardIDs: cardIDs, language: .english) { completed in
            onProgress?(completed, totalRequests)
        }
        guard englishDetails.count == cardIDs.count else {
            throw CardDataSourceError
                .transport(message: "Incomplete English card details for \(setCode): \(englishDetails.count)/\(cardIDs.count)")
        }

        // 3. Per-card localized details — player-visible content: localized name,
        //    language-scoped image URL, localized attack/ability text, localized rarity.
        //    For English, reuse what we already fetched (no extra requests).
        let localizedDetails: [String: TCGDexCardDetailDTO] = if language == .english {
            englishDetails
        } else {
            try await fetchCardDetails(cardIDs: cardIDs, language: language) { completed in
                onProgress?(englishCount + completed, totalRequests)
            }
        }

        // 4. Zip and map. Missing English detail drops the card (no canonical identity).
        //    Missing localized detail falls back to English so a partial translation
        //    still surfaces the card.
        let cards = cardIDs.compactMap { cardID -> PokemonCard? in
            guard let english = englishDetails[cardID] else { return nil }
            let localized = localizedDetails[cardID] ?? english
            return TCGDexMapper.mapCard(
                englishDetail: english,
                localizedDetail: localized,
                language: language,
                fallbackSetCode: setCode,
                fallbackSetAbbreviation: setAbbreviation
            )
        }
        guard cards.count == cardIDs.count else {
            throw CardDataSourceError.malformedResponse(detail: "Incomplete mapped cards for \(setCode)")
        }
        pricingBySetAndLanguage[pricingCacheKey(setCode: setCode, language: language)] = cardIDs.compactMap { cardID in
            guard let english = englishDetails[cardID] else { return nil }
            return TCGDexMapper.mapPricing(englishDetail: english, language: language)
        }
        return cards
    }

    public func fetchPricing(setCode: String, language: CardLanguage) async throws -> [CardPricing] {
        let cacheKey = pricingCacheKey(setCode: setCode, language: language)
        if let cached = pricingBySetAndLanguage[cacheKey] {
            return cached
        }

        let cardIDs = try await fetchEnglishCardIDs(setCode: setCode)
        let englishDetails = try await fetchCardDetails(cardIDs: cardIDs, language: .english)
        let pricing = cardIDs.compactMap { cardID -> CardPricing? in
            guard let english = englishDetails[cardID] else { return nil }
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

    private func fetchCardDetails(
        cardIDs: [String],
        language: CardLanguage,
        onProgress: (@Sendable (Int) -> Void)? = nil
    ) async throws -> [String: TCGDexCardDetailDTO] {
        let urls = cardIDs.compactMap { id -> (String, URL)? in
            guard let url = endpointBuilder.cardDetailURL(language: language, cardID: id) else { return nil }
            return (id, url)
        }
        guard !urls.isEmpty else { return [:] }
        let chunkSize = maxConcurrentFetches
        let client = httpClient
        let decoder = decoder
        var result: [String: TCGDexCardDetailDTO] = [:]
        var cursor = 0
        var completed = 0
        while cursor < urls.count {
            try Task.checkCancellation()
            let end = min(cursor + chunkSize, urls.count)
            let chunk = Array(urls[cursor ..< end])
            try await withThrowingTaskGroup(of: (String, TCGDexCardDetailDTO?).self) { group in
                for (cardID, url) in chunk {
                    group.addTask {
                        do {
                            let data = try await client.data(from: url)
                            let decoded = try decoder.decode(TCGDexCardDetailDTO.self, from: data)
                            guard decoded.id == cardID else {
                                throw CardDataSourceError.malformedResponse(detail: "Card identity mismatch for \(cardID)")
                            }
                            return (cardID, decoded)
                        } catch {
                            if Task.isCancelled {
                                throw CancellationError()
                            }
                            // Missing translations are legitimate. Transport/decoding errors must remain retryable.
                            if case let CardDataSourceError.httpStatus(code, _) = error, code == 404 {
                                return (cardID, nil)
                            }
                            throw error
                        }
                    }
                }
                for try await (cardID, detail) in group {
                    if let detail {
                        result[cardID] = detail
                    }
                    completed += 1
                    onProgress?(completed)
                }
            }
            cursor = end
        }
        return result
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
}
