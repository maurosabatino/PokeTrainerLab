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
        enum Phase: Equatable, Sendable {
            case cardData
            case setBranding
            case cardImages
        }

        let completed: Int
        let total: Int
        let currentSetName: String
        let currentSetFraction: Double
        let phase: Phase
        var isDownloadingImages: Bool { phase == .cardImages }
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
    @ObservationIgnored private var progressStageID: UUID?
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
        progressStageID = nil
        if progress != nil { progress = nil }
    }

    private func run(id: UUID, configuration config: BackgroundDownloadConfiguration) async -> Bool {
        defer {
            if runID == id {
                runID = UUID()
                isRunning = false
                progressStageID = nil
                if progress != nil { progress = nil }
                task = nil
                config.imageProgress.update(nil)
            }
        }
        do {
            let sets = try await config.cardSetRepository.sets(language: config.language)
            guard !sets.isEmpty else { return false }
            // Sets whose card data and branding are already settled (and
            // with no opted-in artwork to fetch) are skipped silently:
            // no progress recount from zero on every launch, no network
            // retry for sets with no published logo. Progress therefore
            // starts at the real settled count and is only published
            // while actual work remains.
            let settled = config.checkpoints.settledIndices(
                among: sets, brandingRequired: config.imagePrefetch != nil
            )
            var completed = settled.count
            for (index, set) in sets.enumerated() where !settled.contains(index) {
                try Task.checkCancellation()
                if try await !ensureCards(for: set, index: completed, total: sets.count, id: id, configuration: config) {
                    failedSetCodes.append(set.code)
                }
                try Task.checkCancellation()
                // Priority order per set: card data (above), then logo/symbol.
                // Card artwork joins only for an explicitly opted-in set.
                await downloadBranding(for: set, index: completed, total: sets.count, id: id, configuration: config)
                try Task.checkCancellation()
                if try await !downloadCardImages(for: set, index: completed, total: sets.count, id: id, configuration: config) {
                    failedSetCodes.append(set.code)
                }
                try Task.checkCancellation()
                completed += 1
            }
            return failedSetCodes.isEmpty
                && (config.imagePrefetch == nil || !config.checkpoints.hasDeferredArtworkFailures(among: sets))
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
        try Task.checkCancellation()
        guard runID == id else { throw CancellationError() }
        update(completed: index, total: total, set: set, fraction: 0, phase: .cardData)
        let stage = UUID()
        progressStageID = stage
        defer { if progressStageID == stage { progressStageID = nil } }
        let limiter = OfflineProgressLimiter()
        let result = await config.orchestrator.syncCards(setCode: set.code, language: config.language) { [weak self] done, count in
            guard limiter.admit() else { return }
            Task { @MainActor in
                guard let self, self.runID == id, self.progressStageID == stage else { return }
                let fraction = count > 0 ? Double(done) / Double(count) : 0
                self.update(completed: index, total: total, set: set, fraction: fraction * 0.85, phase: .cardData)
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

    /// Logo/symbol are small and shown everywhere, so they are part of the
    /// default offline payload. A missing/broken branding URL must not fail
    /// the whole data download or block its checkpoint: it is logged, the
    /// placeholder stays, and the failure is negative-cached for a week
    /// instead of retrying the network on every launch.
    private func downloadBranding(
        for set: CardSet, index: Int, total: Int, id: UUID, configuration config: BackgroundDownloadConfiguration
    ) async {
        guard let imagePrefetch = config.imagePrefetch, !config.checkpoints.isBrandingSettled(set) else { return }
        let optedIn = config.checkpoints.isCardImageOptedIn(set)
        let base = 0.85
        let span = optedIn ? 0.05 : 0.15
        update(completed: index, total: total, set: set, fraction: base, phase: .setBranding)
        let request = ImagePrefetchRequest(sets: [set], kind: .setBranding, maxConcurrent: 2)
        let stage = UUID()
        progressStageID = stage
        defer { if progressStageID == stage { progressStageID = nil } }
        let limiter = OfflineProgressLimiter()
        let result = await imagePrefetch.execute(request: request, language: config.language) { [weak self] value in
            guard limiter.admit() else { return }
            Task { @MainActor in
                guard let self, self.runID == id, self.progressStageID == stage else { return }
                self.update(
                    completed: index, total: total, set: set,
                    fraction: base + value.fraction * span, phase: .setBranding
                )
            }
        }
        // An interrupted pass must not negative-cache a set it never
        // actually tried to finish.
        guard !Task.isCancelled else { return }
        if result.succeeded {
            config.checkpoints.markBrandingComplete(set)
        } else {
            config.logger?.warning("Set branding incomplete for \(set.code): \(result.failed) failures")
            config.checkpoints.markBrandingFailed(set)
        }
    }

    /// Bulk card artwork: explicit per-set opt-in only (see
    /// `ImageDownloadPolicy`). Failure is reported, as before, because the
    /// person asked for this set's images offline.
    private func downloadCardImages(
        for set: CardSet, index: Int, total: Int, id: UUID, configuration config: BackgroundDownloadConfiguration
    ) async throws -> Bool {
        guard config.checkpoints.isCardImageOptedIn(set),
              !config.checkpoints.isCardArtworkSettled(set) else { return true }
        guard let imagePrefetch = config.imagePrefetch else { return true }
        let request = ImagePrefetchRequest(sets: [set], kind: .cardImages, maxConcurrent: 6)
        let stage = UUID()
        progressStageID = stage
        defer { if progressStageID == stage { progressStageID = nil } }
        let limiter = OfflineProgressLimiter()
        let result = await imagePrefetch.execute(request: request, language: config.language) { [weak self] value in
            guard limiter.admit() else { return }
            Task { @MainActor in
                guard let self, self.runID == id, self.progressStageID == stage else { return }
                config.imageProgress.update(value)
                self.update(
                    completed: index, total: total, set: set,
                    fraction: 0.9 + value.fraction * 0.1, phase: .cardImages
                )
            }
        }
        try Task.checkCancellation()
        if result.total > 0 {
            // Terminal counts are not sampled; they also update iOS's
            // continued-processing progress before task completion.
            let value = ImagePrefetchProgress(total: result.total, completed: result.completed)
            config.imageProgress.update(value)
            update(completed: index, total: total, set: set,
                   fraction: 0.9 + value.fraction * 0.1, phase: .cardImages)
        }
        config.imageProgress.update(nil)
        if !result.succeeded || config.checkpoints.isComplete(set) {
            config.checkpoints.recordCardArtworkAttempt(set, succeeded: result.succeeded)
        }
        if !result.succeeded {
            config.logger?.warning("Offline images failed for \(set.code): \(result.failed) failures")
        }
        return result.succeeded
    }

    private func update(completed: Int, total: Int, set: CardSet, fraction: Double, phase: Progress.Phase) {
        let value = Progress(
            completed: completed, total: total, currentSetName: set.name,
            currentSetFraction: fraction, phase: phase
        )
        guard value != progress else { return }
        // Unstructured observation tasks may reach MainActor out of
        // order. Once a newer count is visible, don't step backwards.
        if let progress, value.completed == progress.completed, value.phase == progress.phase,
           value.currentSetFraction < progress.currentSetFraction { return }
        progress = value
        onProgress?(value)
    }
}

// Sample before creating MainActor tasks, not merely before assigning
// observable state. Bursts of sync callbacks must not enqueue thousands
// of UI jobs while the user is navigating. Start/end/phase transitions
// are published explicitly by the coordinator, never through this gate.
final class OfflineProgressLimiter: @unchecked Sendable {
    private let lock = NSLock()
    private var next: ContinuousClock.Instant?

    func admit(now: ContinuousClock.Instant = .now) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let next, now < next { return false }
        next = now + .milliseconds(125)
        return true
    }
}
