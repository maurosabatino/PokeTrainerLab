import SwiftUI

struct RootView: View {
    let dependencyContainer: AppDependencyContainer
    let onResyncRequested: () -> Void
    let onLanguageChanged: () -> Void

    var body: some View {
        TabView {
            CollectionView(
                cardRepository: dependencyContainer.cardRepository,
                cardSetRepository: dependencyContainer.cardSetRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                preloadExpansionMetadataUseCase: dependencyContainer.makePreloadExpansionMetadataUseCase(),
                expansionViewPreferencesStore: dependencyContainer.expansionViewPreferencesStore,
                language: dependencyContainer.userProfileRepository.load().cardLanguage,
                logger: dependencyContainer.logger
            )
            .tabItem {
                Label("Collection", systemImage: "rectangle.stack")
            }

            DecksView(
                cardRepository: dependencyContainer.cardRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                deckRepository: dependencyContainer.deckRepository,
                userProfileRepository: dependencyContainer.userProfileRepository,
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
                userProfileRepository: dependencyContainer.userProfileRepository,
                changeLanguageUseCase: dependencyContainer.makeChangeLanguageUseCase(),
                onLanguageChanged: onLanguageChanged,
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
        onResyncRequested: {},
        onLanguageChanged: {}
    )
}

#Preview("Dark") {
    RootView(
        dependencyContainer: AppDependencyContainer(environment: .bundled),
        onResyncRequested: {},
        onLanguageChanged: {}
    )
    .preferredColorScheme(.dark)
}
