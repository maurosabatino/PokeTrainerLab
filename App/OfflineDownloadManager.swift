import BackgroundTasks
import Observation
import PokeTrainerLabData
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI
import UIKit

/// Cache occupancy split for Settings: set logos/symbols (default offline
/// payload, current card language) versus everything else, which is card
/// artwork loaded on demand, for the open set, or for opted-in sets.
struct ImageCacheStats: Equatable, Sendable {
    let totalBytes: Int64
    let brandingBytes: Int64
    let fileCount: Int
    var cardImageBytes: Int64 { max(0, totalBytes - brandingBytes) }
}

/// iOS owns execution time. The pipeline owns checkpoints and can always resume.
/// Default payload is card data + set logos/symbols; card artwork is bulk
/// downloaded only for explicitly opted-in sets (`ImageDownloadPolicy`).
@Observable
@MainActor
final class OfflineDownloadManager {
    static let resumeIdentifier = "com.maurosabatino.poketrainerlab.offline.resume"
    static let continuedIdentifier = "com.maurosabatino.poketrainerlab.offline.continued"
    let coordinator: BackgroundCardSyncCoordinator
    private(set) var isRequested: Bool
    private(set) var isWaitingForSystem = false
    private(set) var errorMessage: String?
    private(set) var didComplete = false
    private(set) var cacheStats: ImageCacheStats?
    @ObservationIgnored private var container: AppDependencyContainer?
    @ObservationIgnored private var pendingSystemTask: BGTask?
    private let startupLogger = ConsoleAppLogger()
    private let imageProgress: ImagePrefetchCoordinator
    let checkpoints: OfflineDownloadState
    private let scheduler: BGTaskScheduler
    @ObservationIgnored private var systemTask: BGTask?
    @ObservationIgnored private var systemRunID = UUID()
    @ObservationIgnored private var foregroundRunID = UUID()
    @ObservationIgnored private var backgroundLease: UIBackgroundTaskIdentifier = .invalid
    private var activeLanguage: CardLanguage?
    private var registered = false

    init(
        container: AppDependencyContainer? = nil, coordinator: BackgroundCardSyncCoordinator,
        imageProgress: ImagePrefetchCoordinator,
        checkpoints: OfflineDownloadState? = nil, scheduler: BGTaskScheduler = .shared
    ) {
        self.container = container
        self.coordinator = coordinator
        self.imageProgress = imageProgress
        let checkpoints = checkpoints ?? OfflineDownloadState()
        self.checkpoints = checkpoints
        self.scheduler = scheduler
        isRequested = checkpoints.isRequested
        coordinator.onProgress = { [weak self] value in self?.report(value) }
    }

    func configure(container: AppDependencyContainer) {
        self.container = container
        if let pendingSystemTask {
            self.pendingSystemTask = nil
            pendingSystemTask.expirationHandler = nil
            handle(pendingSystemTask)
        }
    }

    func register() {
        guard !registered else { return }
        registered = true
        register(Self.resumeIdentifier)
        register(Self.continuedIdentifier)
    }

    private func register(_ identifier: String) {
        let success = scheduler.register(forTaskWithIdentifier: identifier, using: .main) { [weak self] task in
            MainActor.assumeIsolated {
                guard let self else { task.setTaskCompleted(success: false)
                    return
                }
                self.handle(task)
            }
        }
        if !success {
            startupLogger.error("Background task registration failed: \(identifier)")
        }
    }

    /// Called only from the person's download/resume button, while the app is active.
    func requestOfflineDownload(recheckImagesFor set: CardSet? = nil) async {
        guard let container, !isWaitingForSystem, UIApplication.shared.applicationState == .active else { return }
        let language = container.userProfileRepository.load().cardLanguage
        checkpoints.clearCardArtworkState(for: set)
        checkpoints.request(language: language)
        isRequested = true
        errorMessage = nil
        didComplete = false
        if systemTask == nil {
            let request = BGContinuedProcessingTaskRequest(
                identifier: Self.continuedIdentifier,
                title: L10n.Offline.title, subtitle: L10n.Offline.preparing
            )
            request.strategy = .queue
            isWaitingForSystem = true
            do {
                try await submit(request)
                if !isRequested {
                    scheduler.cancel(taskRequestWithIdentifier: Self.continuedIdentifier)
                }
                return
            } catch {
                isWaitingForSystem = false
                container.logger.warning("Continued processing unavailable: \(error)")
                errorMessage = L10n.Offline.scheduledFallback
            }
        }
        startForeground(language: language)
        await scheduleResume()
    }

    func startForeground(language: CardLanguage) {
        guard let container, UIApplication.shared.applicationState == .active, !checkpoints.isPaused else { return }
        if let activeLanguage, activeLanguage != language {
            pause(userInitiated: false)
        }
        activeLanguage = language
        guard !isWaitingForSystem, systemTask == nil, !coordinator.isRunning else { return }
        let id = UUID()
        foregroundRunID = id
        let work = startWorker(container: container, language: language)
        Task { [weak self] in
            let success = await work.value
            guard let self, foregroundRunID == id else { return }
            finish(success: success)
        }
    }

    func pause(userInitiated: Bool = true) {
        checkpoints.pause(userInitiated: userInitiated)
        isRequested = false
        isWaitingForSystem = false
        foregroundRunID = UUID()
        coordinator.stop()
        imageProgress.update(nil)
        scheduler.cancel(taskRequestWithIdentifier: Self.resumeIdentifier)
        scheduler.cancel(taskRequestWithIdentifier: Self.continuedIdentifier)
        finishSystemTask(success: false)
        endLease()
    }

    func reset() {
        pause(userInitiated: false)
        checkpoints.reset()
    }

    func enteredBackground() async {
        guard isRequested else { coordinator.stop()
            imageProgress.update(nil)
            return
        }
        await scheduleResume()
        guard isRequested, systemTask == nil, coordinator.isRunning, backgroundLease == .invalid else { return }
        backgroundLease = UIApplication.shared.beginBackgroundTask(withName: "Offline catalog handoff") { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.coordinator.stop()
                self.imageProgress.update(nil)
                self.endLease()
            }
        }
    }

    func becameActive() {
        endLease()
        guard let container, container.syncStateRepository.isSyncCompleted else { return }
        startForeground(language: container.userProfileRepository.load().cardLanguage)
    }

    private func handle(_ task: BGTask) {
        guard let container else {
            guard pendingSystemTask == nil else {
                task.setTaskCompleted(success: false)
                return
            }
            pendingSystemTask = task
            task.expirationHandler = { [weak self] in
                Task { @MainActor in
                    guard let self, let pending = self.pendingSystemTask else { return }
                    self.pendingSystemTask = nil
                    pending.expirationHandler = nil
                    pending.setTaskCompleted(success: false)
                    await self.scheduleResume()
                }
            }
            return
        }
        isWaitingForSystem = false
        guard checkpoints.isRequested, container.syncStateRepository.isSyncCompleted, systemTask == nil else {
            task.setTaskCompleted(success: false)
            return
        }
        let id = UUID()
        systemRunID = id
        systemTask = task
        endLease()
        let language = checkpoints.language ?? container.userProfileRepository.load().cardLanguage
        activeLanguage = language
        task.expirationHandler = { [weak self] in
            Task { @MainActor in
                guard let self, self.systemRunID == id else { return }
                // Continued-task expiration also represents a person's Stop action. Never silently restart it.
                if self.systemTask is BGContinuedProcessingTask {
                    self.pause()
                } else {
                    self.coordinator.stop()
                    self.imageProgress.update(nil)
                    self.finishSystemTask(success: false)
                    await self.scheduleResume()
                }
            }
        }
        if let continued = task as? BGContinuedProcessingTask {
            continued.progress.totalUnitCount = 10_000
            continued.progress.completedUnitCount = 0
        }
        foregroundRunID = UUID()
        let work = startWorker(container: container, language: language)
        Task { [weak self] in
            let success = await work.value
            guard let self, systemRunID == id else { return }
            finishSystemTask(success: success)
            finish(success: success)
            if !success, isRequested {
                await scheduleResume()
            }
        }
    }

    /// Explicit per-set opt-in from Expansion. Enabling it also starts (or
    /// resumes) the offline pipeline so the set's artwork is fetched even
    /// after leaving the set; disabling only stops future bulk downloads
    /// and never deletes already cached images.
    func setCardImageOptIn(_ enabled: Bool, for set: CardSet) async {
        checkpoints.setCardImageOptIn(enabled, for: set)
        if enabled {
            await requestOfflineDownload(recheckImagesFor: set)
        }
    }

    var optedInImageSetCount: Int {
        checkpoints.optedInImageSetCount
    }

    func refreshCacheStats() async {
        guard let container, let pipeline = container.imagePipeline else {
            cacheStats = nil
            return
        }
        let language = container.userProfileRepository.load().cardLanguage
        let sets = (try? await container.cardSetRepository.sets(language: language)) ?? []
        let brandingURLs = sets.flatMap { ImageDownloadPolicy.brandingURLs(for: $0) }
        let usage = await pipeline.usage()
        cacheStats = ImageCacheStats(
            totalBytes: usage.totalBytes,
            brandingBytes: await pipeline.usageBytes(for: brandingURLs),
            fileCount: usage.fileCount
        )
    }

    func clearImageCache() async throws {
        try await container?.imagePipeline?.clearCache()
        // Persisted image checkpoints must not survive an empty cache.
        checkpoints.clearBrandingState()
        checkpoints.clearCardArtworkState()
        await refreshCacheStats()
    }

    private func startWorker(container: AppDependencyContainer, language: CardLanguage) -> Task<Bool, Never> {
        // No image pipeline (e.g. bundled previews) must not block the data
        // payload: branding/artwork phases simply skip.
        coordinator.start(BackgroundDownloadConfiguration(
            orchestrator: container.makeSyncOrchestrator(), cardSetRepository: container.cardSetRepository,
            cardRepository: container.cardRepository, language: language, checkpoints: checkpoints,
            imagePrefetch: container.makeImagePrefetchUseCase(), imageProgress: imageProgress,
            logger: container.logger
        ))
    }

    private func finish(success: Bool) {
        endLease()
        if success {
            checkpoints.pause(userInitiated: false)
            isRequested = false
            errorMessage = nil
            didComplete = true
            isWaitingForSystem = false
            scheduler.cancel(taskRequestWithIdentifier: Self.resumeIdentifier)
            scheduler.cancel(taskRequestWithIdentifier: Self.continuedIdentifier)
        } else if isRequested, !coordinator.isRunning {
            errorMessage = L10n.Offline.retryMessage
        }
    }

    private func finishSystemTask(success: Bool) {
        systemRunID = UUID()
        systemTask?.expirationHandler = nil
        systemTask?.setTaskCompleted(success: success)
        systemTask = nil
    }

    private func report(_ value: BackgroundCardSyncCoordinator.Progress) {
        if let task = systemTask as? BGContinuedProcessingTask {
            let units = Int64(value.fraction * 10_000)
            task.progress.completedUnitCount = max(task.progress.completedUnitCount, units)
            task.updateTitle(L10n.Offline.title, subtitle: value.currentSetName)
        }
    }

    private func scheduleResume() async {
        guard isRequested else { return }
        let request = BGProcessingTaskRequest(identifier: Self.resumeIdentifier)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try await submit(request)
            if !isRequested {
                scheduler.cancel(taskRequestWithIdentifier: Self.resumeIdentifier)
            }
        } catch {
            (container?.logger ?? startupLogger).warning("Background resume request failed: \(error)")
            errorMessage = L10n.Offline.scheduledFallback
        }
    }

    private func submit(_ request: BGTaskRequest) async throws {
        try await scheduler.submitTaskRequest(request)
    }

    private func endLease() {
        guard backgroundLease != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundLease)
        backgroundLease = .invalid
    }
}
