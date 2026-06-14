import Foundation

struct TCGDexCardVariant {
    let variantID: String
    let dto: TCGDexCardDTO
    let rawJSON: Data
    let foil: CardFoil?
}

struct TCGDexRemoteExpansionLoader {
    private let endpointBuilder: TCGDexEndpointBuilder
    private let httpClient: MalieHTTPClient
    private let cacheStore: MalieCacheStore?
    private let logger: AppLogger?

    private static let decoder = JSONDecoder()
    private static let maxConcurrency = 20

    init(
        endpointBuilder: TCGDexEndpointBuilder = TCGDexEndpointBuilder(),
        httpClient: MalieHTTPClient,
        cacheStore: MalieCacheStore? = nil,
        logger: AppLogger? = nil
    ) {
        self.endpointBuilder = endpointBuilder
        self.httpClient = httpClient
        self.cacheStore = cacheStore
        self.logger = logger
    }

    func loadCardsWithRawData(
        setCode: String,
        language: CardLanguage
    ) async throws -> [TCGDexCardVariant] {
        let cardIDs = try await fetchCardIDs(setCode: setCode, language: language)
        logger?.info("TCGDex set \(setCode): found \(cardIDs.count) card IDs")

        var results: [TCGDexCardVariant] = []

        await withTaskGroup(of: [TCGDexCardVariant].self) { group in
            var active = 0

            func collect() async {
                if let batch = await group.next() {
                    results.append(contentsOf: batch)
                    active -= 1
                }
            }

            for cardID in cardIDs {
                if active >= Self.maxConcurrency {
                    await collect()
                }
                group.addTask {
                    await fetchCardVariants(cardID: cardID, setCode: setCode, language: language)
                }
                active += 1
            }

            for await batch in group {
                results.append(contentsOf: batch)
            }
        }

        logger?.info("TCGDex set \(setCode): expanded to \(results.count) variants")
        return results
    }

    // MARK: - Private

    private func fetchCardIDs(setCode: String, language: CardLanguage) async throws -> [String] {
        let langID = language.identifier
        let cacheKey = MalieCacheKey.tcgDexSetCardList(setCode: setCode, language: langID)

        if let cached = try await cacheStore?.data(for: cacheKey) {
            let stubs = try Self.decoder.decode([TCGDexCardStubDTO].self, from: cached)
            return stubs.map(\.id)
        }

        let url = endpointBuilder.setURL(setCode: setCode, language: language)
        let data = try await httpClient.data(from: url)

        let setResponse = try Self.decoder.decode(TCGDexSetResponseDTO.self, from: data)
        let stubs = setResponse.cards ?? []

        if let stubsData = try? JSONEncoder().encode(stubs) {
            try? await cacheStore?.save(stubsData, for: cacheKey)
        }

        return stubs.map(\.id)
    }

    private func fetchCardVariants(
        cardID: String,
        setCode: String,
        language: CardLanguage
    ) async -> [TCGDexCardVariant] {
        do {
            let (dto, rawJSON) = try await fetchCard(cardID: cardID, language: language)
            return expandVariants(dto: dto, baseID: "\(setCode)_\(dto.localId)", rawJSON: rawJSON)
        } catch {
            logger?.warning("TCGDex: failed fetching card \(cardID): \(error)")
            return []
        }
    }

    private func fetchCard(cardID: String, language: CardLanguage) async throws -> (TCGDexCardDTO, Data) {
        let langID = language.identifier
        let cacheKey = MalieCacheKey.tcgDexCard(id: cardID, language: langID)

        if let cached = try await cacheStore?.data(for: cacheKey) {
            let dto = try Self.decoder.decode(TCGDexCardDTO.self, from: cached)
            return (dto, cached)
        }

        let url = endpointBuilder.cardURL(cardID: cardID, language: language)
        let data = try await httpClient.data(from: url)
        let dto = try Self.decoder.decode(TCGDexCardDTO.self, from: data)

        try? await cacheStore?.save(data, for: cacheKey)
        return (dto, data)
    }

    private func expandVariants(
        dto: TCGDexCardDTO,
        baseID: String,
        rawJSON: Data
    ) -> [TCGDexCardVariant] {
        var variants: [TCGDexCardVariant] = []

        // Base card (normal or holo — same record, foil reflects the primary printing)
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

// Minimal response wrappers used only in this file

private struct TCGDexCardStubDTO: Codable {
    let id: String
}

private struct TCGDexSetResponseDTO: Decodable {
    let cards: [TCGDexCardStubDTO]?
}
