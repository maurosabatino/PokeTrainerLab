import Foundation
import Testing
import PokeTrainerLabDomain
@testable import PokeTrainerDataCLI
@testable import PokeTrainerLabData

@Suite(.serialized)
final class SyncCatalogSummaryTests {
    @Test
    func test_recordAggregatesSuccessfulAndFailedSetResults() {
        var summary = SyncCatalogSummary(metadataResult: SyncResult(
            provider: .tcgDex,
            languages: [.init(identifier: "it-IT")],
            seriesUpserted: 2,
            seriesSkipped: 3,
            setsUpserted: 4,
            setsSkipped: 5
        ))

        summary.record(setResult: SyncResult(provider: .tcgDex, cardsUpserted: 10, cardsSkipped: 1))
        summary.record(setResult: SyncResult(
            provider: .tcgDex,
            cardsUpserted: 2,
            cardsSkipped: 3,
            failures: [
                SyncFailure(
                    stage: .cards,
                    language: .init(identifier: "it-IT"),
                    setCode: "sv10",
                    message: "failed"
                )
            ]
        ))

        #expect((summary.seriesUpserted) == 2)
        #expect((summary.seriesSkipped) == 3)
        #expect((summary.setsUpserted) == 4)
        #expect((summary.setsSkipped) == 5)
        #expect((summary.totalSetsProcessed) == 2)
        #expect((summary.successfulSets) == 1)
        #expect((summary.failedSets) == 1)
        #expect((summary.totalCardsUpserted) == 12)
        #expect((summary.totalCardsSkipped) == 4)
        #expect((summary.totalFailures) == 1)
        #expect((summary.exitCode) == .validationFailed)
    }
}
