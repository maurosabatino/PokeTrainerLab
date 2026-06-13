import Foundation
import GRDB

struct InitialSyncResult {
    let totalSets: Int
    let failedSets: [String]
}

struct InitialSyncUseCase {
    let database: AppDatabase
    let expansionLoader: MalieRemoteExpansionLoader
    let syncStateRepository: SyncStateRepository
    let logger: AppLogger?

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

        await withTaskGroup(of: (String?, String).self) { group in
            let maxConcurrency = 4
            var activeTasks = 0

            func collectOne() async {
                guard let (failedName, setName) = await group.next() else { return }
                completedCount += 1
                activeTasks -= 1
                if let name = failedName { failedSets.append(name) }
                await onProgress(InitialSyncProgress(
                    totalSets: setsToSync.count,
                    completedSets: completedCount,
                    currentSetName: setName,
                    phase: .downloadingCards
                ))
            }

            for (cardSet, setDTO) in setsToSync {
                if activeTasks >= maxConcurrency {
                    await collectOne()
                }
                group.addTask {
                    await downloadAndSave(cardSet: cardSet, setDTO: setDTO)
                }
                activeTasks += 1
            }

            for await (failedName, setName) in group {
                completedCount += 1
                if let name = failedName { failedSets.append(name) }
                await onProgress(InitialSyncProgress(
                    totalSets: setsToSync.count,
                    completedSets: completedCount,
                    currentSetName: setName,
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
        return InitialSyncResult(totalSets: setsToSync.count, failedSets: failedSets)
    }

    // MARK: - Private

    private func loadCatalog() throws -> SetMetadataCatalogDTO {
        guard let url = Bundle.main.url(forResource: "sets_metadata", withExtension: "json") else {
            throw InitialSyncError.catalogNotFound
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(SetMetadataCatalogDTO.self, from: data)
    }

    private func populateMetadata(catalog: SetMetadataCatalogDTO) async throws {
        try await database.dbWriter.write { db in
            for (seriesIndex, series) in catalog.series.enumerated() {
                let namesJSON = (try? JSONSerialization.data(withJSONObject: series.names))
                    .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                var seriesRecord = SeriesRecord(id: series.id, namesJSON: namesJSON, sortOrder: seriesIndex)
                try seriesRecord.upsert(db)

                for (setIndex, setDTO) in series.sets.enumerated() {
                    let masterVariantsJSON = (try? JSONSerialization.data(withJSONObject: setDTO.masterSetVariants))
                        .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
                    var setRecord = CardSetRecord(
                        code: setDTO.malieCode,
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
                        var langRecord = CardSetLanguageRecord(
                            setCode: setDTO.malieCode,
                            language: langCode,
                            name: langDTO.name,
                            maliePath: langDTO.maliePath,
                            malieHash: langDTO.malieHash,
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
                let langRecord = CardSetLanguageRecord(
                    setCode: setDTO.malieCode,
                    language: language.identifier,
                    name: langDTO.name,
                    maliePath: langDTO.maliePath,
                    malieHash: langDTO.malieHash,
                    logoURL: langDTO.logoURL
                )
                let setRecord = CardSetRecord(
                    code: setDTO.malieCode,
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

    private func downloadAndSave(
        cardSet: CardSet,
        setDTO: SetMetadataDTO
    ) async -> (failedSetName: String?, setName: String) {
        do {
            let data = try await expansionLoader.loadRawData(set: cardSet)
            let dtos = try JSONDecoder().decode([MalieCardDTO].self, from: data)
            guard let jsonArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                throw InitialSyncError.invalidSetJSON(setCode: cardSet.code)
            }

            let batchSize = 50
            for startIndex in stride(from: 0, to: dtos.count, by: batchSize) {
                let endIndex = min(startIndex + batchSize, dtos.count)
                let dtoBatch = Array(dtos[startIndex..<endIndex])
                let jsonBatch = Array(jsonArray[startIndex..<endIndex])

                var records: [PokemonCardRecord] = []
                for (dto, dict) in zip(dtoBatch, jsonBatch) {
                    let card = MalieCardMapper.map(dto)
                    guard let jsonData = try? JSONSerialization.data(withJSONObject: dict),
                          let cardDataJSON = String(data: jsonData, encoding: .utf8) else {
                        logger?.warning("Skipping card \(card.identity.variantID): JSON serialization failed")
                        continue
                    }
                    records.append(PokemonCardRecord(
                        id: card.identity.variantID,
                        setCode: card.setCode,
                        language: card.language.identifier,
                        deckLimitID: card.identity.deckLimitID,
                        name: card.name,
                        cardType: card.cardType.rawValue,
                        regulationMark: card.regulationMark,
                        foilType: card.foil?.type,
                        foilMask: card.foil?.mask,
                        cardDataJSON: cardDataJSON
                    ))
                }

                try await database.dbWriter.write { db in
                    for record in records {
                        try record.upsert(db)
                    }
                }
            }

            logger?.info("Synced set \(cardSet.code): \(dtos.count) cards")
            return (nil, cardSet.name)
        } catch {
            logger?.error("Failed syncing set \(cardSet.code): \(error)")
            return (cardSet.name, cardSet.name)
        }
    }
}

enum InitialSyncError: Error {
    case catalogNotFound
    case invalidSetJSON(setCode: String)
}
