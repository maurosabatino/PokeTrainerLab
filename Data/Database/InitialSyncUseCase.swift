import Foundation
import GRDB

struct InitialSyncUseCase {
    let database: AppDatabase
    let catalogBuilder: DynamicSetCatalogBuilder
    let syncStateRepository: SyncStateRepository
    let logger: AppLogger?

    // Downloads and stores only series/set/language metadata. Returns the built catalog
    // so the caller can pass it to CardSyncCoordinator without rebuilding.
    func executeMetadataSync(
        onProgress: @escaping @Sendable (InitialSyncProgress) async -> Void
    ) async throws -> SetMetadataCatalogDTO {
        let catalog = try await catalogBuilder.build()
        let allSets = catalog.series.flatMap(\.sets)

        await onProgress(InitialSyncProgress(
            totalSets: allSets.count,
            completedSets: 0,
            currentSetName: "",
            phase: .loadingMetadata
        ))

        try await populateMetadata(catalog: catalog)

        await onProgress(InitialSyncProgress(
            totalSets: allSets.count,
            completedSets: allSets.count,
            currentSetName: "",
            phase: .finalizing
        ))

        syncStateRepository.markSyncCompleted(version: catalog.version)
        return catalog
    }

    // MARK: - Private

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
                    // Preserve a previously-backfilled count when the catalog has none for this set.
                    // ensureMainSetCount() in SetCardDownloadUseCase may have raised this value
                    // based on the actual download size — re-applying the catalog's 0 would erase it.
                    let existingCount = try Int.fetchOne(
                        db,
                        sql: "SELECT main_set_count FROM cardSet WHERE code = ?",
                        arguments: [code]
                    ) ?? 0
                    let effectiveCount = setDTO.mainSetCount > 0 ? setDTO.mainSetCount : existingCount
                    let setRecord = CardSetRecord(
                        code: code,
                        seriesID: series.id,
                        abbr: setDTO.abbr,
                        releaseDate: setDTO.releaseDate,
                        type: setDTO.type,
                        mainSetCount: effectiveCount,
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
}

enum InitialSyncError: Error {
    case invalidSetJSON(setCode: String)
}
