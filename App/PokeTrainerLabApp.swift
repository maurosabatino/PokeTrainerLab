import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI
import UIKit
import PokeTrainerLabDesignSystem

@main
struct PokeTrainerLabApp: App {
    @UIApplicationDelegateAdaptor(UserDataPushAppDelegate.self) private var pushDelegate
    @Environment(\.scenePhase) private var scenePhase
    private let startup: Task<AppDependencyContainer, Never>
    @State private var dependencyContainer: AppDependencyContainer?
    private let imagePrefetchCoordinator: ImagePrefetchCoordinator
    private let backgroundCardSyncCoordinator: BackgroundCardSyncCoordinator
    private let offlineDownloads: OfflineDownloadManager
    @State private var isSyncComplete = false
    @State private var homeReady = false
    @State private var languageEpoch = UUID()

    init() {
        let images = ImagePrefetchCoordinator()
        let cards = BackgroundCardSyncCoordinator()
        imagePrefetchCoordinator = images
        backgroundCardSyncCoordinator = cards
        let downloads = OfflineDownloadManager(coordinator: cards, imageProgress: images)
        offlineDownloads = downloads
        downloads.register()
        startup = Task {
            let database = await AppDependencyContainer.prepareProductionDatabase()
            let container = AppDependencyContainer(environment: .remoteCached, preparedDatabase: database)
            downloads.configure(container: container)
            return container
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let dependencyContainer {
                    appContent(dependencyContainer)
                } else {
                    // Launch loading is a shimmer skeleton, never a
                    // full-screen spinner (static under Reduce Motion).
                    ZStack {
                        AppAppearance.persistedTheme().palette.background.ignoresSafeArea()
                        PTLStateView(PTLStateContent(kind: .loading, title: L10n.Common.loading))
                    }
                }
            }
            .task {
                guard dependencyContainer == nil else { return }
                let container = await startup.value
                isSyncComplete = container.syncStateRepository.isSyncCompleted
                dependencyContainer = container
                PerformanceSignpost.event("Startup.ContainerReady")
            }
        }
    }

    private func appContent(_ dependencyContainer: AppDependencyContainer) -> some View {
        // AppThemeEnvironment republishes the theme the instant the
        // selection changes (see its doc); RootView re-wraps every
        // sheet, whose environment is captured at presentation time.
        AppThemeEnvironment(appearance: dependencyContainer.appearance) {
        Group {
            if isSyncComplete {
                RootView(
                    dependencyContainer: dependencyContainer,
                    imagePrefetchCoordinator: imagePrefetchCoordinator,
                    backgroundCardSyncCoordinator: backgroundCardSyncCoordinator,
                    offlineDownloads: offlineDownloads,
                    onResyncRequested: {
                        offlineDownloads.pause(userInitiated: false)
                        homeReady = false
                        isSyncComplete = false
                    },
                    onLanguageChanged: {
                        offlineDownloads.pause(userInitiated: false)
                        homeReady = false
                        languageEpoch = UUID()
                    },
                    onHomeReady: { homeReady = true }
                )
                .id(languageEpoch)
            } else {
                let language = dependencyContainer.userProfileRepository.load().cardLanguage
                InitialSyncView(
                    viewModel: InitialSyncViewModel(
                        orchestrator: dependencyContainer.makeCardSyncService(),
                        languages: [language],
                        syncStateRepository: dependencyContainer.syncStateRepository,
                        onCompleted: { isSyncComplete = true },
                        logger: dependencyContainer.logger,
                        localCatalogAvailable: {
                            (try? await CatalogSnapshotSeeder.hasLocalCatalog(in: dependencyContainer.database, language: language)) ?? false
                        }
                    )
                )
            }
        }
        .environment(\.ptlImagePipeline, dependencyContainer.imagePipelineForDisplay)
        }
        .task(id: "\(isSyncComplete)-\(homeReady)-\(languageEpoch)", priority: .background) {
            guard isSyncComplete, homeReady else { return }
            let language = dependencyContainer.userProfileRepository.load().cardLanguage
            do {
                let sets = try await dependencyContainer.cardSetRepository.sets(language: language)
                guard !sets.isEmpty else {
                    dependencyContainer.syncStateRepository.resetSync()
                    homeReady = false
                    isSyncComplete = false
                    return
                }
                try Task.checkCancellation()
                offlineDownloads.startForeground(language: language)
            } catch is CancellationError {
                return
            } catch {
                dependencyContainer.logger.error("Cannot resume catalog: \(error)")
            }
        }
        .task(id: "\(scenePhase)-\(isSyncComplete)") {
            guard scenePhase == .active, isSyncComplete else { return }
            pushDelegate.configure(engine: dependencyContainer.userDataSyncEngine)
            await AutomaticUserDataSync(
                engine: dependencyContainer.userDataSyncEngine,
                database: dependencyContainer.database,
                logger: dependencyContainer.logger
            ).run()
        }
        .onReceive(NotificationCenter.default.publisher(for: .userDataSyncStatusChanged).receive(on: DispatchQueue.main)) { _ in
            pushDelegate.configure(engine: dependencyContainer.userDataSyncEngine)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active where homeReady: offlineDownloads.becameActive()
            case .background:
                pushDelegate.flushBeforeSuspension()
                Task { await offlineDownloads.enteredBackground() }
            default: break
            }
        }
    }
}
