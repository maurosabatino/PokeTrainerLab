import Foundation

struct TCGDexCardVariant {
    let variantID: String
    let dto: TCGDexCardDTO
    let rawJSON: Data
    let foil: CardFoil?
}

struct TCGDexLoadResult {
    let variants: [TCGDexCardVariant]
    let logoURL: String?    // language-specific logo base URL (append .png for display)
    let symbolURL: String?  // language-independent symbol base URL (append .png for display)
}

struct TCGDexRemoteExpansionLoader {
    private let endpointBuilder: TCGDexEndpointBuilder
    private let httpClient: HTTPDataClient
    private let cacheStore: DataCacheStore?
    private let logger: AppLogger?

    private static let decoder = JSONDecoder()
    private static let maxConcurrency = 8
    private static let maxRetries = 2
    private static let englishLanguage = CardLanguage(identifier: "en-US")

    init(
        endpointBuilder: TCGDexEndpointBuilder = TCGDexEndpointBuilder(),
        httpClient: HTTPDataClient,
        cacheStore: DataCacheStore? = nil,
        logger: AppLogger? = nil
    ) {
        self.endpointBuilder = endpointBuilder
        self.httpClient = httpClient
        self.cacheStore = cacheStore
        self.logger = logger
    }

    func load(
        setCode: String,
        language: CardLanguage
    ) async throws -> TCGDexLoadResult {
        let setData = try await buildCardRefs(setCode: setCode, language: language)
        let cardRefs = setData.refs
        logger?.info("TCGDex set \(setCode): \(cardRefs.count) refs for \(language.identifier)")

        var variants: [TCGDexCardVariant] = []

        await withTaskGroup(of: [TCGDexCardVariant].self) { group in
            var active = 0

            func collect() async {
                if let batch = await group.next() {
                    variants.append(contentsOf: batch)
                    active -= 1
                }
            }

            for cardRef in cardRefs {
                if active >= Self.maxConcurrency {
                    await collect()
                }
                group.addTask {
                    await fetchCardVariants(cardRef: cardRef, setCode: setCode)
                }
                active += 1
            }

            for await batch in group {
                variants.append(contentsOf: batch)
            }
        }

        logger?.info("TCGDex set \(setCode): expanded to \(variants.count) variants")
        return TCGDexLoadResult(variants: variants, logoURL: setData.logoURL, symbolURL: setData.symbolURL)
    }

    // MARK: - Fallback strategy

    // Fetches stubs for the target language, then overlays English for any missing cards.
    // Returns card refs + logo URL (target language preferred) + symbol URL (language-independent).
    private func buildCardRefs(
        setCode: String,
        language: CardLanguage
    ) async throws -> TCGDexSetData {
        let targetResponse = try await fetchSetResponse(setCode: setCode, language: language)
        let targetStubs = targetResponse.cards ?? []

        // English is the reference — no further fallback needed
        if language.identifier == Self.englishLanguage.identifier {
            let refs = targetStubs.map { TCGDexCardRef(id: $0.id, localId: $0.resolvedLocalId, language: language) }
            return TCGDexSetData(refs: refs, logoURL: targetResponse.logo, symbolURL: targetResponse.symbol)
        }

        // Fetch English stubs to detect and fill missing cards
        let englishResponse: TCGDexSetResponseDTO
        do {
            englishResponse = try await fetchSetResponse(setCode: setCode, language: Self.englishLanguage)
        } catch {
            logger?.warning("TCGDex \(setCode): English fallback unavailable (\(error)), using \(language.identifier) only")
            let refs = targetStubs.map { TCGDexCardRef(id: $0.id, localId: $0.resolvedLocalId, language: language) }
            return TCGDexSetData(refs: refs, logoURL: targetResponse.logo, symbolURL: targetResponse.symbol)
        }

        var refs = targetStubs.map { TCGDexCardRef(id: $0.id, localId: $0.resolvedLocalId, language: language) }

        let availableLocalIds = Set(targetStubs.map(\.resolvedLocalId))
        for stub in englishResponse.cards ?? [] where !availableLocalIds.contains(stub.resolvedLocalId) {
            refs.append(TCGDexCardRef(id: stub.id, localId: stub.resolvedLocalId, language: Self.englishLanguage))
        }

        let fallbackCount = refs.count - targetStubs.count
        if fallbackCount > 0 {
            let englishCount = englishResponse.cards?.count ?? 0
            logger?.info(
                "TCGDex \(setCode): \(language.identifier) \(targetStubs.count)/\(englishCount) cards, " +
                "\(fallbackCount) falling back to English"
            )
        }

        // Logo: target language preferred; symbol is language-independent (use from either response)
        let logoURL = targetResponse.logo ?? englishResponse.logo
        let symbolURL = targetResponse.symbol ?? englishResponse.symbol

        return TCGDexSetData(refs: refs, logoURL: logoURL, symbolURL: symbolURL)
    }

    // MARK: - Private fetch helpers

    private func fetchSetResponse(setCode: String, language: CardLanguage) async throws -> TCGDexSetResponseDTO {
        let langID = language.identifier
        let cacheKey = DataCacheKey.tcgDexSetCardList(setCode: setCode, language: langID)

        if let cached = try await cacheStore?.data(for: cacheKey),
           let response = try? Self.decoder.decode(TCGDexSetResponseDTO.self, from: cached),
           !(response.cards ?? []).isEmpty {
            return response
        }

        let url = endpointBuilder.setURL(setCode: setCode, language: language)
        let data = try await httpClient.data(from: url)
        let response = try Self.decoder.decode(TCGDexSetResponseDTO.self, from: data)

        try? await cacheStore?.save(data, for: cacheKey)
        return response
    }

    private func fetchCardVariants(cardRef: TCGDexCardRef, setCode: String) async -> [TCGDexCardVariant] {
        do {
            let (dto, rawJSON) = try await fetchCard(
                cardID: cardRef.id,
                setCode: setCode,
                localId: cardRef.localId,
                language: cardRef.language
            )
            return expandVariants(dto: dto, baseID: "\(setCode)_\(dto.localId)", rawJSON: rawJSON)
        } catch {
            logger?.warning("TCGDex: failed fetching card \(cardRef.id) (\(cardRef.language.identifier)): \(error)")
            return []
        }
    }

    private func fetchCard(
        cardID: String,
        setCode: String,
        localId: String,
        language: CardLanguage
    ) async throws -> (TCGDexCardDTO, Data) {
        let cacheKey = DataCacheKey.tcgDexCard(id: cardID, language: language.identifier)

        if let cached = try await cacheStore?.data(for: cacheKey) {
            let dto = try Self.decoder.decode(TCGDexCardDTO.self, from: cached)
            return (dto, cached)
        }

        let url = endpointBuilder.cardURL(setCode: setCode, localId: localId, language: language)
        var lastError: Error = URLError(.timedOut)
        for attempt in 0 ... Self.maxRetries {
            do {
                if attempt > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(attempt) * 500_000_000)
                }
                let data = try await httpClient.data(from: url)
                let dto = try Self.decoder.decode(TCGDexCardDTO.self, from: data)
                try? await cacheStore?.save(data, for: cacheKey)
                return (dto, data)
            } catch {
                lastError = error
                if attempt < Self.maxRetries {
                    logger?.warning("TCGDex: card \(cardID) attempt \(attempt + 1) failed, retrying: \(error)")
                }
            }
        }
        throw lastError
    }

    private func expandVariants(
        dto: TCGDexCardDTO,
        baseID: String,
        rawJSON: Data
    ) -> [TCGDexCardVariant] {
        var variants: [TCGDexCardVariant] = []

        let baseFoil: CardFoil? = (dto.variants?.holo == true && dto.variants?.normal != true)
            ? CardFoil(type: "holo", mask: nil)
            : nil
        variants.append(TCGDexCardVariant(variantID: baseID, dto: dto, rawJSON: rawJSON, foil: baseFoil))

        if dto.variants?.reverse == true {
            variants.append(TCGDexCardVariant(
                variantID: "\(baseID)_rv",
                dto: dto,
                rawJSON: rawJSON,
                foil: CardFoil(type: "reverseHolo", mask: "reverse")
            ))
        }

        if dto.variants?.firstEdition == true {
            variants.append(TCGDexCardVariant(
                variantID: "\(baseID)_1ed",
                dto: dto,
                rawJSON: rawJSON,
                foil: CardFoil(type: "firstEdition", mask: nil)
            ))
        }

        return variants
    }
}

// MARK: - Private types

private struct TCGDexSetData {
    let refs: [TCGDexCardRef]
    let logoURL: String?
    let symbolURL: String?
}

private struct TCGDexCardRef {
    let id: String
    let localId: String
    let language: CardLanguage
}

private struct TCGDexCardStubDTO: Codable {
    let id: String
    let localId: String?

    // Derives localId from the full id when the field is absent in cached data.
    // TCGDex id format: "{setCode}-{localId}" (e.g. "me04-121" → "121").
    var resolvedLocalId: String {
        if let localId { return localId }
        guard let dashIndex = id.firstIndex(of: "-") else { return id }
        return String(id[id.index(after: dashIndex)...])
    }
}

private struct TCGDexSetResponseDTO: Decodable {
    let cards: [TCGDexCardStubDTO]?
    let logo: String?    // language-specific logo base URL
    let symbol: String?  // language-independent symbol base URL
}
