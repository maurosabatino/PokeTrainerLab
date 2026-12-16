import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain

struct SyncCatalogCommand {
    func run(databasePath: String, language: CardLanguage) async throws -> CLIExitCode {
        let database = try CommandSupport.database(path: databasePath)
        let orchestrator = SyncOrchestrator(dataSource: TCGDexCardDataSource(), database: database)
        let metadataResult = await orchestrator.syncMetadata(languages: [language])
        print("metadata sync:")
        CommandSupport.printSyncResult(metadataResult)

        let sets = try await database.cardSetRepository.sets(language: language)
        var summary = SyncCatalogSummary(metadataResult: metadataResult)
        guard !sets.isEmpty else {
            summary.printFinalSummary()
            return summary.exitCode
        }

        for (index, set) in sets.enumerated() {
            print("[\(index + 1)/\(sets.count)] \(set.code) \(set.name)")
            let result = await orchestrator.syncCards(setCode: set.code, language: language)
            summary.record(setResult: result)
            print(
                "cards upserted=\(result.cardsUpserted) " +
                "skipped=\(result.cardsSkipped) failures=\(result.failures.count)"
            )
            for failure in result.failures {
                print("failure stage=\(failure.stage.rawValue) set=\(set.code): \(failure.message)")
            }
        }

        summary.printFinalSummary()
        return summary.exitCode
    }
}

struct SyncCatalogSummary: Equatable {
    var seriesUpserted: Int
    var seriesSkipped: Int
    var setsUpserted: Int
    var setsSkipped: Int
    private(set) var totalSetsProcessed: Int
    private(set) var successfulSets: Int
    private(set) var failedSets: Int
    private(set) var partialSets: Int
    private(set) var totalCardsUpserted: Int
    private(set) var totalCardsSkipped: Int
    private(set) var totalFailures: Int

    init(metadataResult: SyncResult) {
        self.seriesUpserted = metadataResult.seriesUpserted
        self.seriesSkipped = metadataResult.seriesSkipped
        self.setsUpserted = metadataResult.setsUpserted
        self.setsSkipped = metadataResult.setsSkipped
        self.totalSetsProcessed = 0
        self.successfulSets = 0
        self.failedSets = 0
        self.partialSets = 0
        self.totalCardsUpserted = 0
        self.totalCardsSkipped = 0
        self.totalFailures = metadataResult.failures.count
    }

    mutating func record(setResult: SyncResult) {
        totalSetsProcessed += 1
        totalCardsUpserted += setResult.cardsUpserted
        totalCardsSkipped += setResult.cardsSkipped
        totalFailures += setResult.failures.count
        if setResult.isPartial {
            partialSets += 1
        }
        if setResult.failures.isEmpty {
            successfulSets += 1
        } else {
            failedSets += 1
        }
    }

    var exitCode: CLIExitCode {
        totalFailures == 0 ? .success : .validationFailed
    }

    func printFinalSummary() {
        print("")
        print("catalog sync summary")
        print("series upserted: \(seriesUpserted)")
        print("series skipped: \(seriesSkipped)")
        print("sets upserted: \(setsUpserted)")
        print("sets skipped: \(setsSkipped)")
        print("total sets processed: \(totalSetsProcessed)")
        print("successful sets: \(successfulSets)")
        print("failed sets: \(failedSets)")
        print("partial sets: \(partialSets)")
        print("total cards upserted: \(totalCardsUpserted)")
        print("total cards skipped: \(totalCardsSkipped)")
        print("total failures: \(totalFailures)")
    }
}
