import Foundation
import Observation
import PokeTrainerLabData
import PokeTrainerLabDomain

protocol BackgroundSetSyncing: Sendable {
    func syncCards(setCode: String, language: CardLanguage, onProgress: (@Sendable (Int, Int) -> Void)?) async -> SyncResult
}

extension SyncOrchestrator: BackgroundSetSyncing {}

@MainActor
struct BackgroundDownloadConfiguration {
    let orchestrator: any BackgroundSetSyncing
    let cardSetRepository: CardSetRepository
    let cardRepository: CardRepository
    let language: CardLanguage
    let checkpoints: OfflineDownloadState
    let imagePrefetch: (any BackgroundImagePrefetching)?
    let imageProgress: ImagePrefetchCoordinator
    let logger: AppLogger?
}

/// One resumable pipeline for foreground, continued-processing and scheduled tasks.
@Observable
@MainActor
final class BackgroundCardSyncCoordinator {
    struct Progress: Equatable, Sendable {
        let completed: Int
        let total: Int
        let currentSetName: String
        let currentSetFraction: Double
        let isDownloadingImages: Bool
        var fraction: Double {
            guard total > 0 else { return 0 }
            return min(1, (Double(completed) + currentSetFraction) / Double(total))
        }
    }

    private(set) var progress: Progress?
    private(set) var isRunning = false
    private(set) var failedSetCodes: [String] = []
    @ObservationIgnored private var task: Task<Bool, Never>?
    @ObservationIgnored private var runID = UUID()
    @ObservationIgnored var onProgress: ((Progress) -> Void)?

    @discardableResult
    func start(_ configuration: BackgroundDownloadConfiguration) -> Task<Bool, Never> {
        if let task, isRunning {
            return task
        }
        let id = UUID()
        runID = id
        isRunning = true
        failedSetCodes = []
        let work = Task { [weak self] in
            guard let self else { return false }
            return await run(id: id, configuration: configuration)
        }
        task = work
        return work
    }

    func stop() {
        runID = UUID()
        task?.cancel()
        task = nil
        isRunning = false
        progress = nil
    }

    private func run(id: UUID, configuration config: BackgroundDownloadConfiguration) async -> Bool {
        defer {
            if runID == id {
                runID = UUID()
                isRunning = false
                progress = nil
                task = nil
                config.imageProgress.update(nil)
            }
        }
        do {
            let sets = try await config.cardSetRepository.sets(language: config.language)
            guard !sets.isEmpty else { return false }
            for (index, set) in sets.enumerated() {
                try Task.checkCancellation()
                update(completed: index, total: sets.count, set: set, fraction: 0, images: false)
                if try await !ensureCards(for: set, index: index, total: sets.count, id: id, configuration: config) {
                    failedSetCodes.append(set.code)
                }
                try Task.checkCancellation()
                if try await !downloadImages(for: set, index: index, total: sets.count, id: id, configuration: config) {
                    failedSetCodes.append(set.code)
                }
                try Task.checkCancellation()
                update(completed: index + 1, total: sets.count, set: set, fraction: 0, images: false)
            }
            return failedSetCodes.isEmpty
        } catch is CancellationError {
            return false
        } catch {
            config.logger?.error("Offline download failed: \(error)")
            return false
        }
    }

    private func ensureCards(
        for set: CardSet, index: Int, total: Int, id: UUID, configuration config: BackgroundDownloadConfiguration
    ) async throws -> Bool {
        if config.checkpoints.isComplete(set) {
            return true
        }
        let existing = try await config.cardRepository.cards(set: set)
        let expected = max(set.totalCount, set.recordsCount)
        let baseCount = Set(existing.filter { $0.sourceMetadata.provider == .tcgDex && $0.foil == nil }.map(\.id)).count
        if !config.checkpoints.hasCheckpoint(set), expected > 0, baseCount >= expected {
            config.checkpoints.markComplete(set)
            return true
        }
        let result = await config.orchestrator.syncCards(setCode: set.code, language: config.language) { [weak self] done, count in
            Task { @MainActor in
                guard let self, self.runID == id else { return }
                let fraction = count > 0 ? Double(done) / Double(count) : 0
                self.update(completed: index, total: total, set: set, fraction: fraction * 0.5, images: false)
            }
        }
        try Task.checkCancellation()
        guard result.isComplete else {
            config.logger?.warning(
                "Offline catalog partial for \(set.code): "
                    + "\(result.failures.first?.message ?? "incomplete coverage")"
            )
            return false
        }
        config.checkpoints.markComplete(set)
        return true
    }

    private func downloadImages(
        for set: CardSet, index: Int, total: Int, id: UUID, configuration config: BackgroundDownloadConfiguration
    ) async throws -> Bool {
        guard let imagePrefetch = config.imagePrefetch else { return true }
        update(completed: index, total: total, set: set, fraction: 0.5, images: true)
        let result = await imagePrefetch.execute(sets: [set], language: config.language) { [weak self] value in
            Task { @MainActor in
                guard let self, self.runID == id else { return }
                config.imageProgress.update(value)
                self.update(completed: index, total: total, set: set, fraction: 0.5 + value.fraction * 0.5, images: true)
            }
        }
        try Task.checkCancellation()
        config.imageProgress.update(nil)
        if !result.succeeded {
            config.logger?.warning("Offline images failed for \(set.code): \(result.failed) failures")
        }
        return result.succeeded
    }

    private func update(completed: Int, total: Int, set: CardSet, fraction: Double, images: Bool) {
        let value = Progress(
            completed: completed, total: total, currentSetName: set.name,
            currentSetFraction: fraction, isDownloadingImages: images
        )
        progress = value
        onProgress?(value)
    }
}
