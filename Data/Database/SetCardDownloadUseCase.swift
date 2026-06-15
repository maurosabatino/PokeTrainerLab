import Foundation
import GRDB

struct SetCardDownloadResult {
    let setCode: String
    let setName: String
    let cardCount: Int
    let failed: Bool
    let skippedCards: Int
}

struct SetCardDownloadUseCase {
    let database: AppDatabase
    let expansionLoader: MalieRemoteExpansionLoader
    let tcgDexLoader: TCGDexRemoteExpansionLoader
    let logger: AppLogger?

    private static let decoder = JSONDecoder()

    func execute(
        cardSet: CardSet,
        setDTO: SetMetadataDTO,
        language: CardLanguage
    ) async -> SetCardDownloadResult {
        if setDTO.isTCGDex {
            return await downloadTCGDex(cardSet: cardSet, setDTO: setDTO, language: language)
        } else {
            return await downloadMalie(cardSet: cardSet)
        }
    }

    // Filters catalog to sets that support the given language, building CardSet domain objects.
    static func buildSetsForLanguage(
        catalog: SetMetadataCatalogDTO,
        language: CardLanguage
    ) -> [(CardSet, SetMetadataDTO)] {
        catalog.series.flatMap { series in
            series.sets.compactMap { setDTO -> (CardSet, SetMetadataDTO)? in
                guard let langDTO = setDTO.languages[language.identifier] else { return nil }
                let code = setDTO.resolvedCode
                let langRecord = CardSetLanguageRecord(
                    setCode: code,
                    language: language.identifier,
                    name: langDTO.name,
                    maliePath: langDTO.maliePath ?? "",
                    malieHash: langDTO.malieHash ?? "",
                    logoURL: langDTO.logoURL
                )
                let setRecord = CardSetRecord(
                    code: code,
                    seriesID: series.id,
                    abbr: setDTO.abbr,
                    releaseDate: setDTO.releaseDate,
                    type: setDTO.type,
                    mainSetCount: setDTO.mainSetCount,
                    masterSetVariantsJSON: "[]",
                    isPrerelease: setDTO.isPrerelease,
                    symbolURL: setDTO.symbol,
                    syncVersion: 1,
                    sortOrder: 0
                )
                let cardSet = CardSetRecordMapper.toDomain(record: setRecord, language: langRecord)
                return (cardSet, setDTO)
            }
        }
    }

    // MARK: - Private

    private func downloadMalie(cardSet: CardSet) async -> SetCardDownloadResult {
        do {
            let data = try await expansionLoader.loadRawData(set: cardSet)
            let dtos = try Self.decoder.decode([MalieCardDTO].self, from: data)
            guard let jsonArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                throw SetCardDownloadError.invalidSetJSON(setCode: cardSet.code)
            }

            let batchSize = 50
            var totalSkipped = 0
            for startIndex in stride(from: 0, to: dtos.count, by: batchSize) {
                let endIndex = min(startIndex + batchSize, dtos.count)
                let dtoBatch = Array(dtos[startIndex ..< endIndex])
                let jsonBatch = Array(jsonArray[startIndex ..< endIndex])

                let skipped = try await database.dbWriter.write { db -> Int in
                    var skippedCount = 0
                    for (dto, dict) in zip(dtoBatch, jsonBatch) {
                        let card = MalieCardMapper.map(dto)
                        guard let jsonData = try? JSONSerialization.data(withJSONObject: dict),
                              let cardDataJSON = String(data: jsonData, encoding: .utf8)
                        else {
                            skippedCount += 1
                            continue
                        }
                        try PokemonCardRecord(
                            id: card.identity.variantID,
                            setCode: card.setCode,
                            language: card.language.identifier,
                            deckLimitID: card.identity.deckLimitID,
                            name: card.name,
                            cardType: card.cardType.rawValue,
                            regulationMark: card.regulationMark,
                            foilType: card.foil?.type,
                            foilMask: card.foil?.mask,
                            cardDataJSON: cardDataJSON,
                            sourceProvider: CardSourceProvider.malie.rawValue
                        ).upsert(db)
                    }
                    return skippedCount
                }
                totalSkipped += skipped
            }

            try await ensureMainSetCount(setCode: cardSet.code, downloaded: dtos.count)
            logger?.info("Synced Malie set \(cardSet.code): \(dtos.count) cards, skipped: \(totalSkipped)")
            return SetCardDownloadResult(
                setCode: cardSet.code, setName: cardSet.name,
                cardCount: dtos.count, failed: false, skippedCards: totalSkipped
            )
        } catch {
            logger?.error("Failed syncing Malie set \(cardSet.code): \(error)")
            return SetCardDownloadResult(
                setCode: cardSet.code, setName: cardSet.name,
                cardCount: 0, failed: true, skippedCards: 0
            )
        }
    }

    private func downloadTCGDex(
        cardSet: CardSet,
        setDTO: SetMetadataDTO,
        language: CardLanguage
    ) async -> SetCardDownloadResult {
        guard let tcgDexCode = setDTO.tcgDexCode else {
            logger?.error("TCGDex set \(cardSet.code) missing tcgDexCode in catalog")
            return SetCardDownloadResult(
                setCode: cardSet.code, setName: cardSet.name,
                cardCount: 0, failed: true, skippedCards: 0
            )
        }

        do {
            let loadResult = try await tcgDexLoader.load(setCode: tcgDexCode, language: language)

            let batchSize = 50
            var totalSkipped = 0
            for startIndex in stride(from: 0, to: loadResult.variants.count, by: batchSize) {
                let endIndex = min(startIndex + batchSize, loadResult.variants.count)
                let batch = Array(loadResult.variants[startIndex ..< endIndex])

                let skipped = try await database.dbWriter.write { db -> Int in
                    var skippedCount = 0
                    for variant in batch {
                        let card = TCGDexCardMapper.map(
                            variant.dto,
                            variantID: variant.variantID,
                            setCode: cardSet.code,
                            language: language,
                            abbreviation: cardSet.abbreviation,
                            foil: variant.foil
                        )
                        guard let cardDataJSON = String(data: variant.rawJSON, encoding: .utf8) else {
                            skippedCount += 1
                            continue
                        }
                        try PokemonCardRecord(
                            id: variant.variantID,
                            setCode: cardSet.code,
                            language: language.identifier,
                            deckLimitID: card.identity.deckLimitID,
                            name: card.name,
                            cardType: card.cardType.rawValue,
                            regulationMark: card.regulationMark,
                            foilType: variant.foil?.type,
                            foilMask: variant.foil?.mask,
                            cardDataJSON: cardDataJSON,
                            sourceProvider: CardSourceProvider.tcgDex.rawValue
                        ).upsert(db)
                    }
                    return skippedCount
                }
                totalSkipped += skipped
            }

            try await saveTCGDexSetURLs(
                setCode: cardSet.code,
                language: language,
                logoURL: loadResult.logoURL,
                symbolURL: loadResult.symbolURL
            )
            try await ensureMainSetCount(setCode: cardSet.code, downloaded: loadResult.variants.count)

            logger?.info("Synced TCGDex set \(tcgDexCode): \(loadResult.variants.count) variants, skipped: \(totalSkipped)")
            return SetCardDownloadResult(
                setCode: cardSet.code, setName: cardSet.name,
                cardCount: loadResult.variants.count, failed: false, skippedCards: totalSkipped
            )
        } catch {
            logger?.error("Failed syncing TCGDex set \(tcgDexCode): \(error)")
            return SetCardDownloadResult(
                setCode: cardSet.code, setName: cardSet.name,
                cardCount: 0, failed: true, skippedCards: 0
            )
        }
    }

    // Backfills cardSet.main_set_count when the catalog couldn't resolve a count
    // (e.g. set absent from /v2/en/sets). Never reduces an existing positive value, so
    // the authoritative count from the catalog is preserved across syncs.
    private func ensureMainSetCount(setCode: String, downloaded: Int) async throws {
        guard downloaded > 0 else { return }
        try await database.dbWriter.write { db in
            try db.execute(
                sql: "UPDATE cardSet SET main_set_count = MAX(main_set_count, ?) WHERE code = ?",
                arguments: [downloaded, setCode]
            )
        }
    }

    private func saveTCGDexSetURLs(
        setCode: String,
        language: CardLanguage,
        logoURL: String?,
        symbolURL: String?
    ) async throws {
        let symbolURLFull = symbolURL.map { "\($0).png" }
        let logoURLFull = logoURL.map { "\($0).png" }
        guard logoURLFull != nil || symbolURLFull != nil else { return }
        try await database.dbWriter.write { db in
            if let symbolURLFull {
                try db.execute(
                    sql: "UPDATE cardSet SET symbol_url = ? WHERE code = ?",
                    arguments: [symbolURLFull, setCode]
                )
            }
            if let logoURLFull {
                try db.execute(
                    sql: "UPDATE cardSetLanguage SET logo_url = ? WHERE set_code = ? AND language = ?",
                    arguments: [logoURLFull, setCode, language.identifier]
                )
            }
        }
    }
}

enum SetCardDownloadError: Error {
    case invalidSetJSON(setCode: String)
}
