import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain

/// Adapts the data-layer `SyncOrchestrator` to the Features-facing
/// `CardSyncService` boundary protocol.
struct CardSyncServiceAdapter: CardSyncService {
    private let orchestrator: SyncOrchestrator

    init(orchestrator: SyncOrchestrator) {
        self.orchestrator = orchestrator
    }

    func syncMetadata(languages: [CardLanguage]) async -> CardSyncSummary {
        Self.summary(from: await orchestrator.syncMetadata(languages: languages))
    }

    func syncCards(setCode: String, language: CardLanguage) async -> CardSyncSummary {
        Self.summary(from: await orchestrator.syncCards(setCode: setCode, language: language))
    }

    private static func summary(from result: SyncResult) -> CardSyncSummary {
        CardSyncSummary(
            setsUpserted: result.setsUpserted,
            setsSkipped: result.setsSkipped,
            cardsUpserted: result.cardsUpserted,
            cardsSkipped: result.cardsSkipped,
            failures: result.failures.map {
                CardSyncFailureSummary(
                    stage: $0.stage.rawValue, language: $0.language,
                    setCode: $0.setCode, message: $0.message
                )
            },
            coverage: result.coverage
        )
    }
}

/// Adapts the data-layer CSV loader to the Features-facing boundary protocol.
struct CollectionImportFileLoaderAdapter: CollectionImportFileLoading {
    func load(_ url: URL) throws -> ParsedCollectionImport {
        try CollectionCSVFileLoader().load(url)
    }
}
