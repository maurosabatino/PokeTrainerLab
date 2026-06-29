import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabData

@main
struct PokeTrainerLabApp: App {
    private let dependencyContainer = AppDependencyContainer(environment: .remoteCached)
    private let imagePrefetchCoordinator = ImagePrefetchCoordinator()
    private let backgroundCardSyncCoordinator = BackgroundCardSyncCoordinator()
    @State private var isSyncComplete: Bool
    @State private var languageEpoch = UUID()

    init() {
        _isSyncComplete = State(initialValue: dependencyContainer.syncStateRepository.isSyncCompleted)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if isSyncComplete {
                    RootView(
                        dependencyContainer: dependencyContainer,
                        imagePrefetchCoordinator: imagePrefetchCoordinator,
                        backgroundCardSyncCoordinator: backgroundCardSyncCoordinator,
                        onResyncRequested: { isSyncComplete = false },
                        onLanguageChanged: { languageEpoch = UUID() }
                    )
                    .id(languageEpoch)
                } else {
                    let language = dependencyContainer.userProfileRepository.load().cardLanguage
                    InitialSyncView(
                        viewModel: InitialSyncViewModel(
                            orchestrator: dependencyContainer.makeSyncOrchestrator(),
                            languages: [language],
                            syncStateRepository: dependencyContainer.syncStateRepository,
                            onCompleted: { isSyncComplete = true },
                            logger: dependencyContainer.logger
                        )
                    )
                }
            }
            .environment(\.imageDiskCache, dependencyContainer.imageDiskCache)
            // Background card sync — runs after InitialSync completes so the user
            // can browse the (empty) catalogue immediately, while cards fill in
            // set-by-set. Restarted whenever the active language changes.
            .task(id: "\(isSyncComplete)-\(languageEpoch.uuidString)", priority: .background) {
                guard isSyncComplete else { return }
                let language = dependencyContainer.userProfileRepository.load().cardLanguage
                let sets = (try? await dependencyContainer.cardSetRepository.sets(language: language)) ?? []
                guard !sets.isEmpty else {
                    dependencyContainer.logger.warning(
                        "Stored sync state is complete but catalog has no sets for \(language.identifier); resetting sync"
                    )
                    dependencyContainer.syncStateRepository.resetSync()
                    isSyncComplete = false
                    return
                }
                backgroundCardSyncCoordinator.start(
                    orchestrator: dependencyContainer.makeSyncOrchestrator(),
                    cardSetRepository: dependencyContainer.cardSetRepository,
                    cardRepository: dependencyContainer.cardRepository,
                    language: language,
                    logger: dependencyContainer.logger
                )
            }
            .task(id: isSyncComplete, priority: .background) {
                guard isSyncComplete else { return }
                guard let useCase = dependencyContainer.makeImagePrefetchUseCase() else { return }
                let language = dependencyContainer.userProfileRepository.load().cardLanguage
                let sets = (try? await dependencyContainer.cardSetRepository.sets(language: language)) ?? []
                guard !sets.isEmpty else { return }
                let coordinator = imagePrefetchCoordinator
                await useCase.execute(sets: sets, language: language) { progress in
                    Task { @MainActor in coordinator.update(progress) }
                }
                Task { @MainActor in coordinator.update(nil) }
            }
        }
    }
}
