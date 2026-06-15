import Foundation
import GRDB

struct ChangeLanguageUseCase {
    let database: AppDatabase
    let catalogBuilder: DynamicSetCatalogBuilder
    let setCardDownloadUseCase: SetCardDownloadUseCase
    let userProfileRepository: any UserProfileRepository

    func downloadedLanguages() async throws -> Set<CardLanguage> {
        try await database.dbWriter.read { db in
            let identifiers = try String.fetchAll(db, sql: "SELECT DISTINCT language FROM pokemonCard")
            return Set(identifiers.map { CardLanguage(identifier: $0) })
        }
    }

    func execute(
        newLanguage: CardLanguage,
        onProgress: (@Sendable (InitialSyncProgress) -> Void)?
    ) async throws {
        let downloaded = try await downloadedLanguages()
        if downloaded.contains(newLanguage) {
            var profile = userProfileRepository.load()
            profile.cardLanguage = newLanguage
            userProfileRepository.save(profile)
            return
        }

        let catalog = try await catalogBuilder.build()
        let setsToSync = SetCardDownloadUseCase.buildSetsForLanguage(catalog: catalog, language: newLanguage)
        var completedCount = 0

        await withTaskGroup(of: SetCardDownloadResult.self) { group in
            let maxConcurrency = 4
            var activeTasks = 0

            func collectOne() async {
                guard let result = await group.next() else { return }
                completedCount += 1
                activeTasks -= 1
                onProgress?(InitialSyncProgress(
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
                let capturedSet = cardSet
                let capturedDTO = setDTO
                let capturedLang = newLanguage
                group.addTask {
                    await setCardDownloadUseCase.execute(
                        cardSet: capturedSet,
                        setDTO: capturedDTO,
                        language: capturedLang
                    )
                }
                activeTasks += 1
            }

            for await result in group {
                completedCount += 1
                onProgress?(InitialSyncProgress(
                    totalSets: setsToSync.count,
                    completedSets: completedCount,
                    currentSetName: result.setName,
                    phase: .downloadingCards
                ))
            }
        }

        var profile = userProfileRepository.load()
        profile.cardLanguage = newLanguage
        userProfileRepository.save(profile)
    }
}
