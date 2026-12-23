import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class InitialSyncViewModel {
    private(set) var error: String?
    private(set) var isCompleted: Bool = false
    private(set) var isRunning: Bool = false
    private(set) var lastResult: CardSyncSummary?
    private(set) var partialWarning: String?
    private(set) var hasLocalCatalog = false

    private let orchestrator: any CardSyncService
    private let languages: [CardLanguage]
    private let syncStateRepository: SyncStateRepository
    private let onCompleted: () -> Void
    private let logger: AppLogger?
    private let localCatalogAvailable: (() async -> Bool)?

    init(
        orchestrator: any CardSyncService,
        languages: [CardLanguage],
        syncStateRepository: SyncStateRepository,
        onCompleted: @escaping () -> Void,
        logger: AppLogger? = nil,
        localCatalogAvailable: (() async -> Bool)? = nil
    ) {
        self.orchestrator = orchestrator
        self.languages = languages
        self.syncStateRepository = syncStateRepository
        self.onCompleted = onCompleted
        self.logger = logger
        self.localCatalogAvailable = localCatalogAvailable
    }

    func startSync() async {
        guard !isRunning, !isCompleted else { return }
        error = nil
        partialWarning = nil
        isRunning = true
        defer { isRunning = false }
        hasLocalCatalog = await localCatalogAvailable?() ?? false

        // Metadata only (series + sets). Card downloads happen on-demand when
        // the user opens a set — see ExpansionViewModel.load.
        let result = await orchestrator.syncMetadata(languages: languages)
        lastResult = result
        if result.isPartial {
            let partial = result.partialCoverage.first
            partialWarning = L10n.InitialSync.partialSync(
                obtained: partial?.obtainedCount ?? 0,
                expected: partial?.expectedCount ?? 0
            )
            logger?.warning(
                "InitialSync partial coverage detailFailures=\(result.detailFailures.count) "
                    + "complete=\(result.isComplete)"
            )
        }
        if !result.failures.isEmpty {
            logger?.warning("InitialSync completed with \(result.failures.count) failures")
            for failure in result.failures {
                logger?.warning(
                    "InitialSync failure stage=\(failure.stage) language=\(failure.language.identifier) message=\(failure.message)"
                )
            }
        }

        guard result.setsUpserted + result.setsSkipped > 0 else {
            error = result.failures.first?.message ?? L10n.InitialSync.emptyCatalogError
            logger?.warning("InitialSync did not persist any sets; keeping sync incomplete")
            return
        }

        // A required scope below the completeness threshold is not silently
        // checkpointed: the view offers a targeted retry, or an explicit
        // choice to continue with the partial catalog.
        guard result.isComplete else { return }
        completeSync()
    }

    func continueWithPartialCatalog() {
        guard !isRunning, !isCompleted, lastResult?.isPartial == true || hasLocalCatalog else { return }
        logger?.warning("User chose to continue with a partial/local initial catalog; provider completeness not established")
        completeSync()
    }

    private func completeSync() {
        syncStateRepository.markSyncCompleted(version: 1)
        isCompleted = true
        onCompleted()
    }

    func retry() async { await startSync() }
}
