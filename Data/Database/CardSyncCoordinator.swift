import Foundation
import Observation

struct CardSyncProgress {
    let totalSets: Int
    let completedSets: Int
    let currentSetName: String

    var fraction: Double {
        guard totalSets > 0 else { return 0 }
        return Double(completedSets) / Double(totalSets)
    }
}

@Observable @MainActor final class CardSyncCoordinator {
    private(set) var progress: CardSyncProgress?
    private(set) var isRunning = false
    private(set) var downloadedSetCodes: Set<String> = []

    func start(
        catalog: SetMetadataCatalogDTO,
        downloadUseCase: SetCardDownloadUseCase,
        database: AppDatabase,
        language: CardLanguage
    ) async {
        guard !isRunning else { return }
        isRunning = true

        let setsToSync = SetCardDownloadUseCase.buildSetsForLanguage(catalog: catalog, language: language)

        let countsBySetCode: [String: Int]
        do {
            countsBySetCode = try await database.cardCountBySetCode(language: language.identifier)
        } catch {
            isRunning = false
            return
        }

        let incompleteSets = setsToSync.filter { cardSet, setDTO in
            let downloaded = countsBySetCode[cardSet.code] ?? 0
            // When the catalog knows the expected count, redownload until DB matches.
            if setDTO.mainSetCount > 0 {
                return downloaded < setDTO.mainSetCount
            }
            // Catalog couldn't resolve a card count (set missing from /v2/en/sets);
            // download once so the user gets *some* data instead of an empty tile.
            return downloaded == 0
        }

        guard !incompleteSets.isEmpty else {
            isRunning = false
            return
        }

        progress = CardSyncProgress(totalSets: incompleteSets.count, completedSets: 0, currentSetName: "")
        var completedCount = 0

        // Inline throttling loop — avoids nested local functions that are nonisolated.
        await withTaskGroup(of: SetCardDownloadResult.self) { group in
            let maxConcurrency = 4
            var activeTasks = 0

            for (cardSet, setDTO) in incompleteSets {
                while activeTasks >= maxConcurrency {
                    guard let result = await group.next() else { break }
                    completedCount += 1
                    activeTasks -= 1
                    if !result.failed { downloadedSetCodes.insert(result.setCode) }
                    progress = CardSyncProgress(
                        totalSets: incompleteSets.count,
                        completedSets: completedCount,
                        currentSetName: result.setName
                    )
                }
                let capturedSet = cardSet
                let capturedDTO = setDTO
                let capturedLang = language
                group.addTask {
                    await downloadUseCase.execute(cardSet: capturedSet, setDTO: capturedDTO, language: capturedLang)
                }
                activeTasks += 1
            }

            for await result in group {
                completedCount += 1
                if !result.failed { downloadedSetCodes.insert(result.setCode) }
                progress = CardSyncProgress(
                    totalSets: incompleteSets.count,
                    completedSets: completedCount,
                    currentSetName: result.setName
                )
            }
        }

        isRunning = false
        progress = nil
    }
}
