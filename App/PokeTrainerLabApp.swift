import SwiftUI

@main
struct PokeTrainerLabApp: App {
    private let dependencyContainer = AppDependencyContainer(environment: .remoteCached)
    private let imagePrefetchCoordinator = ImagePrefetchCoordinator()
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
                        onResyncRequested: { isSyncComplete = false },
                        onLanguageChanged: { languageEpoch = UUID() }
                    )
                    .id(languageEpoch)
                } else {
                    InitialSyncView(
                        viewModel: InitialSyncViewModel(
                            useCase: dependencyContainer.makeInitialSyncUseCase(),
                            userProfileRepository: dependencyContainer.userProfileRepository,
                            onCompleted: { isSyncComplete = true },
                            logger: dependencyContainer.logger
                        )
                    )
                }
            }
            .environment(\.imageDiskCache, dependencyContainer.imageDiskCache)
            .task(id: isSyncComplete, priority: .background) {
                guard isSyncComplete else { return }
                guard let useCase = dependencyContainer.makeImagePrefetchUseCase() else { return }
                let language = dependencyContainer.userProfileRepository.load().cardLanguage
                let sets = await (try? dependencyContainer.cardSetRepository.sets(language: language)) ?? []
                let coordinator = imagePrefetchCoordinator
                await useCase.execute(sets: sets, language: language) { progress in
                    Task { @MainActor in coordinator.update(progress) }
                }
                Task { @MainActor in coordinator.update(nil) }
            }
        }
    }
}
