import SwiftUI

struct RootView: View {
    let dependencyContainer: AppDependencyContainer
    let onResyncRequested: () -> Void

    var body: some View {
        TabView {
            CollectionView(
                cardRepository: dependencyContainer.cardRepository,
                cardSetRepository: dependencyContainer.cardSetRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                preloadExpansionMetadataUseCase: dependencyContainer.makePreloadExpansionMetadataUseCase(),
                expansionViewPreferencesStore: dependencyContainer.expansionViewPreferencesStore,
                logger: dependencyContainer.logger
            )
            .tabItem {
                Label("Collection", systemImage: "rectangle.stack")
            }

            DecksView(
                cardRepository: dependencyContainer.cardRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                deckRepository: dependencyContainer.deckRepository,
                logger: dependencyContainer.logger
            )
            .tabItem {
                Label("Decks", systemImage: "square.stack.3d.up")
            }

            SearchView(
                cardRepository: dependencyContainer.cardRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                logger: dependencyContainer.logger
            )
            .tabItem {
                Label("Cerca", systemImage: "magnifyingglass")
            }

            SettingsView(
                syncStateRepository: dependencyContainer.syncStateRepository,
                imageCache: dependencyContainer.imageDiskCache,
                onDatabaseReset: {
                    try dependencyContainer.eraseDatabase()
                    dependencyContainer.syncStateRepository.resetSync()
                    onResyncRequested()
                },
                onResyncRequested: onResyncRequested
            )
            .tabItem {
                Label("Impostazioni", systemImage: "gearshape")
            }
        }
    }
}

#Preview("Light") {
    RootView(
        dependencyContainer: AppDependencyContainer(environment: .bundled),
        onResyncRequested: {}
    )
}

#Preview("Dark") {
    RootView(
        dependencyContainer: AppDependencyContainer(environment: .bundled),
        onResyncRequested: {}
    )
    .preferredColorScheme(.dark)
}
