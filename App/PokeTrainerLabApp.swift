import SwiftUI

@main
struct PokeTrainerLabApp: App {
    private let dependencyContainer = AppDependencyContainer(environment: .remoteCached)
    private let imagePrefetchCoordinator = ImagePrefetchCoordinator()
    private let cardSyncCoordinator = CardSyncCoordinator()
    @State private var isSyncComplete: Bool
    @State private var languageEpoch = UUID()
    @State private var syncedCatalog: SetMetadataCatalogDTO?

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
                        cardSyncCoordinator: cardSyncCoordinator,
                        onResyncRequested: { isSyncComplete = false },
                        onLanguageChanged: { languageEpoch = UUID() }
                    )
                    .id(languageEpoch)
                } else {
                    InitialSyncView(
                        viewModel: InitialSyncViewModel(
                            useCase: dependencyContainer.makeInitialSyncUseCase(),
                            onCompleted: { catalog in
                                syncedCatalog = catalog
                                isSyncComplete = true
                            },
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
            .task(id: isSyncComplete, priority: .background) {
                guard isSyncComplete else { return }
                let language = dependencyContainer.userProfileRepository.load().cardLanguage
                let catalog: SetMetadataCatalogDTO?
                if let already = syncedCatalog {
                    catalog = already
                } else {
                    catalog = try? await dependencyContainer.makeCatalogBuilder().build()
                }
                guard let catalog else { return }
                await cardSyncCoordinator.start(
                    catalog: catalog,
                    downloadUseCase: dependencyContainer.makeSetCardDownloadUseCase(),
                    database: dependencyContainer.database,
                    language: language
                )
            }
        }
    }
}
