import Foundation
import Observation
import PokeTrainerLabDomain
import PokeTrainerLabData

@Observable
@MainActor
final class InitialSyncViewModel {
    private(set) var error: String?
    private(set) var isCompleted: Bool = false
    private(set) var isRunning: Bool = false
    private(set) var lastResult: SyncResult?

    private let orchestrator: SyncOrchestrator
    private let languages: [CardLanguage]
    private let syncStateRepository: SyncStateRepository
    private let onCompleted: () -> Void
    private let logger: AppLogger?

    init(
        orchestrator: SyncOrchestrator,
        languages: [CardLanguage],
        syncStateRepository: SyncStateRepository,
        onCompleted: @escaping () -> Void,
        logger: AppLogger? = nil
    ) {
        self.orchestrator = orchestrator
        self.languages = languages
        self.syncStateRepository = syncStateRepository
        self.onCompleted = onCompleted
        self.logger = logger
    }

    func startSync() async {
        error = nil
        isRunning = true
        defer { isRunning = false }

        // Metadata only (series + sets). Card downloads happen on-demand when
        // the user opens a set — see ExpansionViewModel.load.
        let result = await orchestrator.syncMetadata(languages: languages)
        lastResult = result
        if !result.failures.isEmpty {
            logger?.warning("InitialSync completed with \(result.failures.count) failures")
        }
        // Mark complete even with per-language failures — partial catalogue is
        // better than blocking the user on UI. Failures are surfaced via lastResult.
        syncStateRepository.markSyncCompleted(version: 1)
        isCompleted = true
        onCompleted()
    }

    func retry() async { await startSync() }
}
