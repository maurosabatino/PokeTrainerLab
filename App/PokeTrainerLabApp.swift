import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

@main
struct PokeTrainerLabApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let dependencyContainer: AppDependencyContainer
    private let imagePrefetchCoordinator: ImagePrefetchCoordinator
    private let backgroundCardSyncCoordinator: BackgroundCardSyncCoordinator
    private let offlineDownloads: OfflineDownloadManager
    @State private var isSyncComplete: Bool
    @State private var languageEpoch = UUID()

    init() {
        let container = AppDependencyContainer(environment: .remoteCached)
        let images = ImagePrefetchCoordinator()
        let cards = BackgroundCardSyncCoordinator()
        dependencyContainer = container
        imagePrefetchCoordinator = images
        backgroundCardSyncCoordinator = cards
        offlineDownloads = OfflineDownloadManager(container: container, coordinator: cards, imageProgress: images)
        offlineDownloads.register()
        _isSyncComplete = State(initialValue: container.syncStateRepository.isSyncCompleted)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if isSyncComplete {
                    RootView(
                        dependencyContainer: dependencyContainer,
                        imagePrefetchCoordinator: imagePrefetchCoordinator,
                        backgroundCardSyncCoordinator: backgroundCardSyncCoordinator,
                        offlineDownloads: offlineDownloads,
                        onResyncRequested: { offlineDownloads.pause(userInitiated: false)
                            isSyncComplete = false
                        },
                        onLanguageChanged: { offlineDownloads.pause(userInitiated: false)
                            languageEpoch = UUID()
                        }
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
                            logger: dependencyContainer.logger
                        )
                    )
                }
            }
            .environment(\.ptlImagePipeline, dependencyContainer.imagePipelineForDisplay)
            .environment(\.appTheme, dependencyContainer.appearance.theme)
            .tint(dependencyContainer.appearance.theme.palette.accent)
            .task(id: "\(isSyncComplete)-\(languageEpoch.uuidString)", priority: .background) {
                guard isSyncComplete else { return }
                let language = dependencyContainer.userProfileRepository.load().cardLanguage
                do {
                    let sets = try await dependencyContainer.cardSetRepository.sets(language: language)
                    guard !sets.isEmpty else {
                        dependencyContainer.syncStateRepository.resetSync()
                        isSyncComplete = false
                        return
                    }
                    offlineDownloads.startForeground(language: language)
                } catch {
                    dependencyContainer.logger.error("Cannot resume catalog: \(error)")
                }
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active: offlineDownloads.becameActive()
                case .background: Task { await offlineDownloads.enteredBackground() }
                default: break
                }
            }
        }
    }
}
