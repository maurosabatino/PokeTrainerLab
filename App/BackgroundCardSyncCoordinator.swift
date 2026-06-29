import Foundation
import Observation
import PokeTrainerLabDomain
import PokeTrainerLabData

/// Drives background card downloads for every set in the local catalogue.
///
/// Pattern:
/// 1. After `InitialSync.syncMetadata` populates series + sets, the app starts
///    this coordinator with the current language.
/// 2. The coordinator fetches all sets, filters out the ones that already
///    have cards persisted, then iterates the remaining sets calling
///    `SyncOrchestrator.syncCards(setCode:language:)` one at a time.
/// 3. Per-set progress (`completed/total`) is published so the UI can render
///    a non-blocking progress chip.
///
/// Sequential by design — TCGDex rate-limits aggressive parallel callers and
/// the actor-based SyncOrchestrator already serialises requests internally.
/// Doubling up here would just push pressure onto the network stack.
@Observable
@MainActor
final class BackgroundCardSyncCoordinator {
    struct Progress: Equatable, Sendable {
        let completed: Int
        let total: Int
        let currentSetName: String
        var fraction: Double {
            guard total > 0 else { return 0 }
            return Double(completed) / Double(total)
        }
    }

    private(set) var progress: Progress?
    private(set) var isRunning = false
    private(set) var failedSetCodes: [String] = []

    @ObservationIgnored
    nonisolated(unsafe) private var task: Task<Void, Never>?

    func start(
        orchestrator: SyncOrchestrator,
        cardSetRepository: CardSetRepository,
        cardRepository: CardRepository,
        language: CardLanguage,
        logger: AppLogger? = nil
    ) {
        guard !isRunning else { return }
        task?.cancel()
        isRunning = true
        failedSetCodes = []

        task = Task { [weak self] in
            await self?.run(
                orchestrator: orchestrator,
                cardSetRepository: cardSetRepository,
                cardRepository: cardRepository,
                language: language,
                logger: logger
            )
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        isRunning = false
        progress = nil
    }

    deinit { task?.cancel() }

    private func run(
        orchestrator: SyncOrchestrator,
        cardSetRepository: CardSetRepository,
        cardRepository: CardRepository,
        language: CardLanguage,
        logger: AppLogger?
    ) async {
        defer {
            isRunning = false
            progress = nil
        }

        let allSets: [CardSet]
        do {
            allSets = try await cardSetRepository.sets(language: language)
        } catch {
            logger?.warning("Background sync: cannot read sets — \(error)")
            return
        }
        guard !allSets.isEmpty else {
            logger?.warning("Background sync: no sets found for \(language.identifier); metadata sync is incomplete")
            return
        }

        // Filter out sets that already have cards persisted; user-driven
        // on-demand sync from ExpansionViewModel covers those already.
        var pending: [CardSet] = []
        for set in allSets {
            if Task.isCancelled { return }
            let existing = (try? await cardRepository.cards(set: set)) ?? []
            if existing.isEmpty {
                pending.append(set)
            }
        }
        guard !pending.isEmpty else {
            logger?.info("Background sync: nothing to do, all sets populated")
            return
        }

        logger?.info("Background sync: \(pending.count) sets to download in \(language.identifier)")
        let total = pending.count
        var completed = 0
        progress = Progress(completed: 0, total: total, currentSetName: pending.first?.name ?? "")

        for set in pending {
            if Task.isCancelled { return }
            progress = Progress(completed: completed, total: total, currentSetName: set.name)
            let result = await orchestrator.syncCards(setCode: set.code, language: language)
            if result.hasFailures {
                failedSetCodes.append(set.code)
                logger?.warning("Background sync failed for \(set.code): \(result.failures.first?.message ?? "?")")
            }
            completed += 1
            progress = Progress(completed: completed, total: total, currentSetName: set.name)
        }

        logger?.info("Background sync: done. completed=\(completed) failures=\(failedSetCodes.count)")
    }
}
