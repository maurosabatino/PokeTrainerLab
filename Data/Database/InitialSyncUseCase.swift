import Foundation
import GRDB

struct InitialSyncResult {
    let totalSets: Int
    let failedSets: [String]
    let skippedCards: Int
}

private struct SetDownloadResult {
    let failedSetName: String?
    let setName: String
    let skippedCards: Int
}

struct InitialSyncUseCase {
    let database: AppDatabase
    let expansionLoader: MalieRemoteExpansionLoader
    let tcgDexLoader: TCGDexRemoteExpansionLoader
    let syncStateRepository: SyncStateRepository
    let logger: AppLogger?

    private static let decoder = JSONDecoder()

    func execute(
        language: CardLanguage,
        onProgress: @escaping @Sendable (InitialSyncProgress) async -> Void
    ) async throws -> InitialSyncResult {
        let catalog = try loadCatalog()
        let allSets = catalog.series.flatMap(\.sets)

        await onProgress(InitialSyncProgress(
            totalSets: allSets.count,
            completedSets: 0,
            currentSetName: "",
            phase: .loadingMetadata
        ))

        try await populateMetadata(catalog: catalog)

        let setsToSync = buildSetsForLanguage(catalog: catalog, language: language)
        var failedSets: [String] = []
        var completedCount = 0
        var totalSkipped = 0

        await withTaskGroup(of: SetDownloadResult.self) { group in
            let maxConcurrency = 4
            var activeTasks = 0

            func collectOne() async {
                guard let result = await group.next() else { return }
                completedCount += 1
                activeTasks -= 1
                totalSkipped += result.skippedCards
                if let name = result.failedSetName { failedSets.append(name) }
                await onProgress(InitialSyncProgress(
                    totalSets: setsToSync.count,
                    completedSets: completedCount,
                    currentSetName: result.setName,
                    phase: .downloadingCards
                ))
            }

            for (cardSet, setDTO) in setsToSync {
                if activeTasks >= maxConcurrency {
                    await collectOne()
                }
                group.addTask {
                    if setDTO.isTCGDex {
                        await downloadAndSaveTCGDex(cardSet: cardSet, setDTO: setDTO, language: language)
                    } else {
                        await downloadAndSaveMalie(cardSet: cardSet)
                    }
                }
                activeTasks += 1
            }

            for await result in group {
                completedCount += 1
                totalSkipped += result.skippedCards
                if let name = result.failedSetName { failedSets.append(name) }
                await onProgress(InitialSyncProgress(
                    totalSets: setsToSync.count,
                    completedSets: completedCount,
                    currentSetName: result.setName,
                    phase: .downloadingCards
                ))
            }
        }

        await onProgress(InitialSyncProgress(
            totalSets: setsToSync.count,
            completedSets: setsToSync.count,
            currentSetName: "",
            phase: .finalizing
        ))

        let succeededCount = setsToSync.count - failedSets.count
        if succeededCount > 0 {
            syncStateRepository.markSyncCompleted(version: catalog.version)
        }
        return InitialSyncResult(totalSets: setsToSync.count, failedSets: failedSets, skippedCards: totalSkipped)
    }

    // MARK: - Private

    private func loadCatalog() throws -> SetMetadataCatalogDTO {
        guard let url = Bundle.main.url(forResource: "sets_metadata", withExtension: "json") else {
            throw InitialSyncError.catalogNotFound
        }
        let data = try Data(contentsOf: url)
        return try Self.decoder.decode(SetMetadataCatalogDTO.self, from: data)
    }

    private func populateMetadata(catalog: SetMetadataCatalogDTO) async throws {
        try await database.dbWriter.write { db in
            for (seriesIndex, series) in catalog.series.enumerated() {
                let namesJSON = (try? JSONSerialization.data(withJSONObject: series.names))
                    .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                let seriesRecord = SeriesRecord(id: series.id, namesJSON: namesJSON, sortOrder: seriesIndex)
                try seriesRecord.upsert(db)

                for (setIndex, setDTO) in series.sets.enumerated() {
                    let code = setDTO.resolvedCode
                    let masterVariantsJSON = (try? JSONSerialization.data(withJSONObject: setDTO.masterSetVariants))
                        .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
                    let setRecord = CardSetRecord(
                        code: code,
                        seriesID: series.id,
                        abbr: setDTO.abbr,
                        releaseDate: setDTO.releaseDate,
                        type: setDTO.type,
                        mainSetCount: setDTO.mainSetCount,
                        masterSetVariantsJSON: masterVariantsJSON,
                        isPrerelease: setDTO.isPrerelease,
                        symbolURL: setDTO.symbol,
                        syncVersion: 1,
                        sortOrder: setIndex
                    )
                    try setRecord.upsert(db)

                    for (langCode, langDTO) in setDTO.languages {
                        let langRecord = CardSetLanguageRecord(
                            setCode: code,
                            language: langCode,
                            name: langDTO.name,
                            maliePath: langDTO.maliePath ?? "",
                            malieHash: langDTO.malieHash ?? "",
                            logoURL: langDTO.logoURL
                        )
                        try langRecord.upsert(db)
                    }
                }
            }
        }
    }

    private func buildSetsForLanguage(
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

    private func downloadAndSaveMalie(cardSet: CardSet) async -> SetDownloadResult {
        do {
            let data = try await expansionLoader.loadRawData(set: cardSet)
            let dtos = try Self.decoder.decode([MalieCardDTO].self, from: data)
            guard let jsonArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                throw InitialSyncError.invalidSetJSON(setCode: cardSet.code)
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

            logger?.info("Synced Malie set \(cardSet.code): \(dtos.count) cards, skipped: \(totalSkipped)")
            return SetDownloadResult(failedSetName: nil, setName: cardSet.name, skippedCards: totalSkipped)
        } catch {
            logger?.error("Failed syncing Malie set \(cardSet.code): \(error)")
            return SetDownloadResult(failedSetName: cardSet.name, setName: cardSet.name, skippedCards: 0)
        }
    }

    private func downloadAndSaveTCGDex(
        cardSet: CardSet,
        setDTO: SetMetadataDTO,
        language: CardLanguage
    ) async -> SetDownloadResult {
        guard let tcgDexCode = setDTO.tcgDexCode else {
            logger?.error("TCGDex set \(cardSet.code) missing tcgDexCode in catalog")
            return SetDownloadResult(failedSetName: cardSet.name, setName: cardSet.name, skippedCards: 0)
        }

        do {
            let loadResult = try await tcgDexLoader.load(
                setCode: tcgDexCode,
                language: language
            )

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
                            deckLimitID: variant.variantID,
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

            // Persist logo and symbol URLs to the DB records
            try await saveTCGDexSetURLs(
                setCode: cardSet.code,
                language: language,
                logoURL: loadResult.logoURL,
                symbolURL: loadResult.symbolURL
            )

            logger?.info("Synced TCGDex set \(tcgDexCode): \(loadResult.variants.count) variants, skipped: \(totalSkipped)")
            return SetDownloadResult(failedSetName: nil, setName: cardSet.name, skippedCards: totalSkipped)
        } catch {
            logger?.error("Failed syncing TCGDex set \(tcgDexCode): \(error)")
            return SetDownloadResult(failedSetName: cardSet.name, setName: cardSet.name, skippedCards: 0)
        }
    }

    private func saveTCGDexSetURLs(
        setCode: String,
        language: CardLanguage,
        logoURL: String?,
        symbolURL: String?
    ) async throws {
        // Append .png to base URLs returned by the TCGDex asset server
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

enum InitialSyncError: Error {
    case catalogNotFound
    case invalidSetJSON(setCode: String)
}
