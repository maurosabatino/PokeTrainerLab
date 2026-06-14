import SwiftUI

@main
struct PokeTrainerLabApp: App {
    private let dependencyContainer = AppDependencyContainer(environment: .remoteCached)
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
                        onResyncRequested: { isSyncComplete = false },
                        onLanguageChanged: { languageEpoch = UUID() }
                    )
                    .id(languageEpoch)
                } else {
                    InitialSyncView(
                        viewModel: InitialSyncViewModel(
                            useCase: dependencyContainer.makeInitialSyncUseCase(),
                            ownershipMigrationUseCase: dependencyContainer.makeOwnershipMigrationUseCase(),
                            userProfileRepository: dependencyContainer.userProfileRepository,
                            onCompleted: { isSyncComplete = true },
                            logger: dependencyContainer.logger
                        )
                    )
                }
            }
            .environment(\.imageDiskCache, dependencyContainer.imageDiskCache)
            .environmentObject(dependencyContainer.imagePrefetchCoordinator)
            .task(id: isSyncComplete, priority: .background) {
                guard isSyncComplete else { return }
                guard let useCase = dependencyContainer.makeImagePrefetchUseCase() else { return }
                let language = dependencyContainer.userProfileRepository.load().cardLanguage
                let sets = (try? await dependencyContainer.cardSetRepository.sets(language: language)) ?? []
                let coordinator = dependencyContainer.imagePrefetchCoordinator
                await useCase.execute(sets: sets, language: language) { progress in
                    Task { @MainActor in coordinator.update(progress) }
                }
                Task { @MainActor in coordinator.update(nil) }
            }
        }
    }
}
