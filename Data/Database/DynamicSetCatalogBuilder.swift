import Foundation

// Per-language TCGDex set metadata extracted from `/<lang>/series/{id}` stubs.
// `logo` and `symbol` are base URLs (caller appends `.png`).
struct TCGDexLocalizedSetData {
    let name: String
    let logo: String?
    let symbol: String?
}

struct DynamicSetCatalogBuilder {
    let malieSetIndexLoader: MalieRemoteSetIndexLoader
    let httpClient: HTTPDataClient
    let endpointBuilder: TCGDexEndpointBuilder
    let cacheStore: DataCacheStore?
    let logger: AppLogger?

    private static let decoder = JSONDecoder()

    private static let supportedLanguages = ["it-IT", "en-US", "de-DE", "fr-FR", "es-ES", "pt-BR"]

    // Series names keyed by TCGDex series ID.
    private static let seriesNames: [String: [String: String]] = [
        "sv": [
            "en-US": "Scarlet & Violet", "it-IT": "Scarlatto e Violetto",
            "de-DE": "Karmesin & Purpur", "fr-FR": "Écarlate et Violet",
            "es-ES": "Escarlata y Púrpura", "pt-BR": "Escarlate e Violeta"
        ],
        "me": [
            "en-US": "Mega Evolution", "it-IT": "Megaevoluzione",
            "de-DE": "Mega-Entwicklung", "fr-FR": "Méga-Évolution",
            "es-ES": "Megaevolución", "pt-BR": "Megaevolução"
        ],
        "swsh": [
            "en-US": "Sword & Shield", "it-IT": "Spada e Scudo",
            "de-DE": "Schwert & Schild", "fr-FR": "Épée et Bouclier",
            "es-ES": "Espada y Escudo", "pt-BR": "Espada e Escudo"
        ],
        "sm": [
            "en-US": "Sun & Moon", "it-IT": "Sole e Luna",
            "de-DE": "Sonne & Mond", "fr-FR": "Soleil et Lune",
            "es-ES": "Sol y Luna", "pt-BR": "Sol e Lua"
        ],
        "xy": [
            "en-US": "XY", "it-IT": "XY",
            "de-DE": "XY", "fr-FR": "XY",
            "es-ES": "XY", "pt-BR": "XY"
        ],
        "bw": [
            "en-US": "Black & White", "it-IT": "Nero e Bianco",
            "de-DE": "Schwarz & Weiß", "fr-FR": "Noir & Blanc",
            "es-ES": "Negro & Blanco", "pt-BR": "Negro & Branco"
        ],
        "hgss": [
            "en-US": "HeartGold & SoulSilver", "it-IT": "HeartGold & SoulSilver",
            "de-DE": "HeartGold & SoulSilver", "fr-FR": "HeartGold & SoulSilver",
            "es-ES": "HeartGold & SoulSilver", "pt-BR": "HeartGold & SoulSilver"
        ],
        "dp": [
            "en-US": "Diamond & Pearl", "it-IT": "Diamante & Perla",
            "de-DE": "Diamant & Perl", "fr-FR": "Diamant & Perle",
            "es-ES": "Diamante & Perla", "pt-BR": "Diamante & Pérola"
        ],
        "pl": [
            "en-US": "Platinum", "it-IT": "Platino",
            "de-DE": "Platin", "fr-FR": "Platine",
            "es-ES": "Platino", "pt-BR": "Platina"
        ],
        "col": [
            "en-US": "Call of Legends", "it-IT": "Call of Legends",
            "de-DE": "Call of Legends", "fr-FR": "Call of Legends",
            "es-ES": "Call of Legends", "pt-BR": "Call of Legends"
        ],
        "ex": [
            "en-US": "EX", "it-IT": "EX",
            "de-DE": "EX", "fr-FR": "EX",
            "es-ES": "EX", "pt-BR": "EX"
        ],
        "pop": [
            "en-US": "POP Series", "it-IT": "Serie POP",
            "de-DE": "POP-Serie", "fr-FR": "Série POP",
            "es-ES": "Serie POP", "pt-BR": "Série POP"
        ],
        "lc": [
            "en-US": "Legendary Collection", "it-IT": "Collezione Leggendaria",
            "de-DE": "Legendäre Kollektion", "fr-FR": "Collection Légendaire",
            "es-ES": "Colección Legendaria", "pt-BR": "Coleção Lendária"
        ],
        "ecard": [
            "en-US": "E-Card", "it-IT": "E-Card",
            "de-DE": "E-Card", "fr-FR": "E-Card",
            "es-ES": "E-Card", "pt-BR": "E-Card"
        ],
        "neo": [
            "en-US": "Neo", "it-IT": "Neo",
            "de-DE": "Neo", "fr-FR": "Neo",
            "es-ES": "Neo", "pt-BR": "Neo"
        ],
        "gym": [
            "en-US": "Gym", "it-IT": "Palestra",
            "de-DE": "Gym", "fr-FR": "Gym",
            "es-ES": "Gym", "pt-BR": "Gym"
        ],
        "base": [
            "en-US": "Base Set", "it-IT": "Set Base",
            "de-DE": "Basisset", "fr-FR": "Jeu de Base",
            "es-ES": "Juego Base", "pt-BR": "Jogo Base"
        ],
        "tk": [
            "en-US": "Trainer Kits", "it-IT": "Trainer Kit",
            "de-DE": "Trainer-Kits", "fr-FR": "Kits d'Entraînement",
            "es-ES": "Kits de Entrenador", "pt-BR": "Kits de Treinador"
        ],
        "mc": [
            "en-US": "McDonald's Collection", "it-IT": "Collezione McDonald's",
            "de-DE": "McDonald's Kollektion", "fr-FR": "Collection McDonald's",
            "es-ES": "Colección McDonald's", "pt-BR": "Coleção McDonald's"
        ],
        "tcgp": [
            "en-US": "Pokémon TCG Pocket", "it-IT": "Pokémon GCC Pocket",
            "de-DE": "Pokémon TCG Pocket", "fr-FR": "Pokémon JCC Pocket",
            "es-ES": "Pokémon JCC Pocket", "pt-BR": "Pokémon JCC Pocket"
        ],
        "misc": [
            "en-US": "Miscellaneous", "it-IT": "Varie",
            "de-DE": "Verschiedenes", "fr-FR": "Divers",
            "es-ES": "Varios", "pt-BR": "Diversos"
        ]
    ]

    // Series display order newest-first, using TCGDex series IDs.
    private static let seriesOrder = [
        "me", "sv", "tcgp", "swsh", "sm", "xy", "bw", "col", "hgss", "pl", "dp",
        "ex", "pop", "lc", "ecard", "neo", "gym", "base", "tk", "mc", "misc"
    ]

    func build() async throws -> SetMetadataCatalogDTO {
        async let malieIndexTask = malieSetIndexLoader.loadIndex()
        async let tcgDexSeriesTask = fetchAllTCGDexSeries()
        // GET /v2/en/sets: ordered list oldest→newest + card counts per set.
        async let setsListTask = fetchSetsListData()

        let (malieIndex, tcgDexSeries, setsList) = try await (malieIndexTask, tcgDexSeriesTask, setsListTask)
        logger?.info("DynamicCatalog: \(tcgDexSeries.count) TCGDex series, \(setsList.positions.count) ordered sets")

        let seriesIDs = tcgDexSeries.map(\.id)
        // Localized data (name + logo + symbol) for TCGDex-only sets; failures fall back to English — never throws.
        let localizedData = (try? await fetchLocalizedSetData(seriesIDs: seriesIDs)) ?? [:]

        // Key: Malie set code (e.g. "sv1", "me2-5") → lang → entry
        let malieByCode = buildMalieByCode(from: malieIndex)

        var seriesBuckets: [String: [SetMetadataDTO]] = [:]
        addSetsFromTCGDex(
            tcgDexSeries: tcgDexSeries,
            malieByCode: malieByCode,
            localizedData: localizedData,
            cardCountMap: setsList.cardCounts,
            into: &seriesBuckets
        )

        let series = assembleSeries(from: seriesBuckets, positionMap: setsList.positions)
        logger?.info("DynamicCatalog: built \(series.count) series")
        return SetMetadataCatalogDTO(version: 1, series: series)
    }

    private func buildMalieByCode(from index: MalieSetIndexDTO) -> [String: [String: MalieSetIndexEntryDTO]] {
        var map: [String: [String: MalieSetIndexEntryDTO]] = [:]
        for (langCode, entries) in index.setsByLanguage {
            for entry in entries {
                let code = extractSetCode(from: entry.path)
                map[code, default: [:]][langCode] = entry
            }
        }
        return map
    }

    private func addSetsFromTCGDex(
        tcgDexSeries: [TCGDexSeriesDetailDTO],
        malieByCode: [String: [String: MalieSetIndexEntryDTO]],
        localizedData: [String: [String: TCGDexLocalizedSetData]],
        cardCountMap: [String: Int],
        into buckets: inout [String: [SetMetadataDTO]]
    ) {
        for series in tcgDexSeries {
            for stub in series.sets ?? [] {
                // Normalize TCGDex ID to Malie code format for cross-referencing.
                // "sv01" → "sv1", "sv03.5" → "sv3-5", "me02.5" → "me2-5"
                let malieCode = normalizeTCGDexID(stub.id)
                let setDTO = buildSetDTO(
                    tcgDexSeriesID: series.id,
                    stub: stub,
                    malieCode: malieCode,
                    malieEntries: malieByCode[malieCode],
                    localizedData: localizedData[stub.id],
                    cardCountMap: cardCountMap
                )
                buckets[series.id, default: []].append(setDTO)
            }
        }
    }

    private func buildSetDTO(
        tcgDexSeriesID: String,
        stub: TCGDexSeriesSetStubDTO,
        malieCode: String,
        malieEntries: [String: MalieSetIndexEntryDTO]?,
        localizedData: [String: TCGDexLocalizedSetData]?,
        cardCountMap: [String: Int]
    ) -> SetMetadataDTO {
        // English logo from the default `/series/{id}` fetch; per-language logos come from
        // `/<lang>/series/{id}` and override when present. Symbol is language-independent in TCGDex.
        let englishLogoURL = stub.logo.map { "\($0).png" }
        let symbolURL = stub.symbol.map { "\($0).png" }
        // /v2/en/sets is authoritative for card counts (series stubs may omit cardCount).
        let cardCount = cardCountMap[stub.id]
            ?? stub.cardCount?.official
            ?? stub.cardCount?.total
            ?? 0

        func logoURL(for language: String) -> String? {
            if let localizedLogo = localizedData?[language]?.logo {
                return "\(localizedLogo).png"
            }
            return englishLogoURL
        }

        if let malieEntries = malieEntries {
            // Display metadata (name, abbr, counts) always from TCGDex — single source of truth for UI.
            // Malie entries retained only for maliePath/malieHash, used internally during card download.
            var languages: [String: SetLanguageMetadataDTO] = [:]
            for lang in Self.supportedLanguages {
                let name = localizedData?[lang]?.name ?? stub.name
                let malieEntry = malieEntries[lang]
                languages[lang] = SetLanguageMetadataDTO(
                    name: name,
                    maliePath: malieEntry?.path,
                    malieHash: malieEntry?.hash,
                    logoURL: logoURL(for: lang)
                )
            }
            let abbr = malieEntries["en-US"]?.abbr ?? stub.abbreviation ?? stub.id.uppercased()
            return SetMetadataDTO(
                malieCode: malieCode,
                tcgDexCode: stub.id,
                provider: nil,
                abbr: abbr,
                releaseDate: stub.releaseDate ?? "",
                type: setType(forCode: malieCode),
                mainSetCount: cardCount,
                masterSetVariants: deriveMasterSetVariants(seriesID: tcgDexSeriesID, code: malieCode),
                isPrerelease: false,
                symbol: symbolURL,
                languages: languages
            )
        } else {
            // TCGDex-only: all 6 supported languages get an entry so any language sync picks up this set.
            // Use TCGDex localized name fetched per-language; fall back to English stub name.
            var languages: [String: SetLanguageMetadataDTO] = [:]
            for lang in Self.supportedLanguages {
                let name = localizedData?[lang]?.name ?? stub.name
                languages[lang] = SetLanguageMetadataDTO(
                    name: name,
                    maliePath: nil,
                    malieHash: nil,
                    logoURL: logoURL(for: lang)
                )
            }
            return SetMetadataDTO(
                malieCode: nil,
                tcgDexCode: stub.id,
                provider: "tcgdex",
                abbr: stub.id.uppercased(),
                releaseDate: stub.releaseDate ?? "",
                type: "main",
                mainSetCount: cardCount,
                masterSetVariants: deriveMasterSetVariants(seriesID: tcgDexSeriesID, code: stub.id),
                isPrerelease: false,
                symbol: symbolURL,
                languages: languages
            )
        }
    }

    private func assembleSeries(
        from buckets: [String: [SetMetadataDTO]],
        positionMap: [String: Int]
    ) -> [SeriesMetadataDTO] {
        let knownIDs = Set(Self.seriesOrder)
        let orderedIDs = Self.seriesOrder + Set(buckets.keys).subtracting(knownIDs).sorted()
        return orderedIDs.compactMap { seriesID -> SeriesMetadataDTO? in
            guard let sets = buckets[seriesID], !sets.isEmpty else { return nil }
            let names = Self.seriesNames[seriesID] ?? ["en-US": seriesID]
            // Sort newest-first: higher position in the global sets list = more recent.
            let sorted = sets.sorted {
                let posA = positionMap[$0.tcgDexCode ?? ""] ?? 0
                let posB = positionMap[$1.tcgDexCode ?? ""] ?? 0
                return posA > posB
            }
            return SeriesMetadataDTO(id: seriesID, names: names, sets: sorted)
        }
    }

}

// MARK: - TCGDex fetch helpers

private extension DynamicSetCatalogBuilder {

    // Fetches /v2/en/sets — ordered oldest→newest.
    // Returns position map (higher = more recent) and card-count map (official ?? total ?? 0).
    // Falls back to empty maps on failure.
    func fetchSetsListData() async -> (positions: [String: Int], cardCounts: [String: Int]) {
        do {
            let data = try await fetchCached(url: endpointBuilder.setsListURL(), cacheKey: .tcgDexSetsList)
            let entries = try DynamicSetCatalogBuilder.decoder.decode([TCGDexSetListEntryDTO].self, from: data)
            let positions = Dictionary(uniqueKeysWithValues: entries.enumerated().map { ($1.id, $0) })
            let cardCounts = entries.reduce(into: [String: Int]()) { map, entry in
                let count = entry.cardCount?.official ?? entry.cardCount?.total ?? 0
                if count > 0 { map[entry.id] = count }
            }
            return (positions, cardCounts)
        } catch {
            logger?.warning("DynamicCatalog: failed to fetch sets list: \(error)")
            return ([:], [:])
        }
    }

    // Maps language codes to the TCGDex URL language path segment.
    static let nonEnglishLangPaths: [(code: String, path: String)] = [
        ("it-IT", "it"), ("de-DE", "de"), ("fr-FR", "fr"), ("es-ES", "es"), ("pt-BR", "pt-br")
    ]

    // Fetches series details in all non-English supported languages.
    // Returns: tcgDexSetID → [langCode → TCGDexLocalizedSetData] (name + optional logo + optional symbol)
    // Failures per-language are logged and skipped; callers fall back to English.
    func fetchLocalizedSetData(seriesIDs: [String]) async throws -> [String: [String: TCGDexLocalizedSetData]] {
        typealias LangEntries = (langCode: String, entries: [(setID: String, data: TCGDexLocalizedSetData)])?

        return try await withThrowingTaskGroup(of: LangEntries.self) { group in
            let maxConcurrency = 8
            var active = 0
            var dataMap: [String: [String: TCGDexLocalizedSetData]] = [:]

            func collect() async throws {
                guard let result = try await group.next() else { return }
                active -= 1
                if let (langCode, entries) = result {
                    for (setID, data) in entries { dataMap[setID, default: [:]][langCode] = data }
                }
            }

            for (langCode, langPath) in Self.nonEnglishLangPaths {
                for seriesID in seriesIDs {
                    if active >= maxConcurrency { try await collect() }
                    group.addTask {
                        do {
                            let url = self.endpointBuilder.seriesDetailURL(id: seriesID, languagePath: langPath)
                            let key = DataCacheKey.tcgDexSeries(id: seriesID, language: langPath)
                            let data = try await self.fetchCached(url: url, cacheKey: key)
                            let detail = try Self.decoder.decode(TCGDexSeriesDetailDTO.self, from: data)
                            let entries = (detail.sets ?? []).compactMap {
                                stub -> (String, TCGDexLocalizedSetData)? in
                                guard !stub.name.isEmpty else { return nil }
                                return (stub.id, TCGDexLocalizedSetData(
                                    name: stub.name,
                                    logo: stub.logo,
                                    symbol: stub.symbol
                                ))
                            }
                            return (langCode, entries)
                        } catch {
                            self.logger?.warning("DynamicCatalog: \(seriesID)/\(langPath) names: \(error)")
                            return nil
                        }
                    }
                    active += 1
                }
            }

            for try await result in group {
                if let (langCode, entries) = result {
                    for (setID, data) in entries { dataMap[setID, default: [:]][langCode] = data }
                }
            }

            return dataMap
        }
    }

    func fetchAllTCGDexSeries() async throws -> [TCGDexSeriesDetailDTO] {
        let listData = try await fetchCached(url: endpointBuilder.seriesListURL(), cacheKey: .tcgDexSeriesList)
        let entries = try Self.decoder.decode([TCGDexSeriesListEntryDTO].self, from: listData)

        return try await withThrowingTaskGroup(of: TCGDexSeriesDetailDTO?.self) { group in
            let maxConcurrency = 8
            var active = 0
            var results: [TCGDexSeriesDetailDTO] = []

            func collect() async throws {
                guard let result = try await group.next() else { return }
                active -= 1
                if let detail = result { results.append(detail) }
            }

            for entry in entries {
                if active >= maxConcurrency { try await collect() }
                let seriesID = entry.id
                let url = endpointBuilder.seriesDetailURL(id: seriesID)
                let key = DataCacheKey.tcgDexSeries(id: seriesID)
                group.addTask {
                    do {
                        let data = try await self.fetchCached(url: url, cacheKey: key)
                        return try Self.decoder.decode(TCGDexSeriesDetailDTO.self, from: data)
                    } catch {
                        self.logger?.warning("DynamicCatalog: failed to fetch series \(seriesID): \(error)")
                        return nil
                    }
                }
                active += 1
            }

            for try await result in group {
                if let detail = result { results.append(detail) }
            }

            return results
        }
    }

    func fetchCached(url: URL, cacheKey: DataCacheKey) async throws -> Data {
        if let cached = try await cacheStore?.data(for: cacheKey) {
            return cached
        }
        let data = try await httpClient.data(from: url)
        try? await cacheStore?.save(data, for: cacheKey)
        return data
    }

    // MARK: - Derivation helpers

    // Strips HTML tags (<i>, <b>, etc.) then decodes common HTML entities.
    // Malie CDN names can contain both: e.g. "<i>Megaevoluzione</i>" or "&amp;".
    private func sanitizeName(_ string: String) -> String {
        var result = string
        if result.contains("<") {
            result = result.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        }
        guard result.contains("&") else { return result.trimmingCharacters(in: .whitespaces) }
        let entities: [(String, String)] = [
            ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&apos;", "'"), ("&#39;", "'"), ("&nbsp;", " "),
            ("&eacute;", "é"), ("&egrave;", "è"), ("&agrave;", "à"), ("&ugrave;", "ù"),
            ("&ocirc;", "ô"), ("&uuml;", "ü"), ("&ouml;", "ö"), ("&auml;", "ä"),
            ("&ntilde;", "ñ"), ("&ecirc;", "ê"), ("&iuml;", "ï")
        ]
        result = entities.reduce(result) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
        return result.trimmingCharacters(in: .whitespaces)
    }

    private func normalizeTCGDexID(_ id: String) -> String {
        // Replace half-set marker: "sv03.5" → "sv03-5"
        var result = id.replacingOccurrences(of: ".5", with: "-5")
        // Split into letter prefix and the rest
        let prefix = String(result.prefix(while: { !$0.isNumber }))
        let numPart = String(result.dropFirst(prefix.count))
        guard !numPart.isEmpty else { return result }
        // Strip leading zeros: "03-5" → "3-5", "01" → "1"
        let stripped = String(numPart.drop(while: { $0 == "0" }))
        return prefix + (stripped.isEmpty ? "0" : stripped)
    }

    private func extractSetCode(from path: String) -> String {
        let fileName = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        for lang in Self.supportedLanguages {
            let suffix = ".\(lang)"
            if fileName.hasSuffix(suffix) {
                return String(fileName.dropLast(suffix.count))
            }
        }
        return fileName
    }

    private func setType(forCode code: String) -> String {
        let lower = code.lowercased()
        if lower.hasSuffix("bsp") || lower.hasSuffix("p") { return "promo" }
        if lower.hasSuffix("alt") || lower.hasSuffix("e") { return "other" }
        return "main"
    }

    private func deriveMasterSetVariants(seriesID: String, code: String) -> [String] {
        guard setType(forCode: code) == "main" else { return [] }
        switch seriesID {
        case "sv", "me":
            return ["reverseHolo", "pokeBallHolo", "masterBallHolo"]
        case "swsh", "sm", "xy", "bw", "hgss", "dp", "pl":
            return ["reverseHolo"]
        default:
            return []
        }
    }
}
