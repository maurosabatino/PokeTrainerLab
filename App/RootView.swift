import SwiftUI

struct RootView: View {
    let dependencyContainer: AppDependencyContainer
    let imagePrefetchCoordinator: ImagePrefetchCoordinator
    let cardSyncCoordinator: CardSyncCoordinator
    let onResyncRequested: () -> Void
    let onLanguageChanged: () -> Void

    var body: some View {
        TabView {
            HomeView(
                cardRepository: dependencyContainer.cardRepository,
                database: dependencyContainer.database,
                userProfileRepository: dependencyContainer.userProfileRepository
            )
            .tabItem {
                Label(L10n.Common.Tab.home, systemImage: "house")
            }

            CollectionView(
                cardRepository: dependencyContainer.cardRepository,
                cardSetRepository: dependencyContainer.cardSetRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                preloadExpansionMetadataUseCase: dependencyContainer.makePreloadExpansionMetadataUseCase(),
                expansionViewPreferencesStore: dependencyContainer.expansionViewPreferencesStore,
                imagePrefetchCoordinator: imagePrefetchCoordinator,
                cardSyncCoordinator: cardSyncCoordinator,
                language: dependencyContainer.userProfileRepository.load().cardLanguage,
                logger: dependencyContainer.logger
            )
            .tabItem {
                Label(L10n.Common.Tab.collection, systemImage: "rectangle.stack")
            }

            DecksView(
                cardRepository: dependencyContainer.cardRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                deckRepository: dependencyContainer.deckRepository,
                userProfileRepository: dependencyContainer.userProfileRepository,
                logger: dependencyContainer.logger
            )
            .tabItem {
                Label(L10n.Common.Tab.decks, systemImage: "square.stack.3d.up")
            }

            SearchView(
                cardRepository: dependencyContainer.cardRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                logger: dependencyContainer.logger
            )
            .tabItem {
                Label(L10n.Common.Tab.search, systemImage: "magnifyingglass")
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
                Label(L10n.Common.Tab.settings, systemImage: "gearshape")
            }
        }
    }
}

#Preview("Light") {
    RootView(
        dependencyContainer: AppDependencyContainer(environment: .bundled),
        imagePrefetchCoordinator: ImagePrefetchCoordinator(),
        cardSyncCoordinator: CardSyncCoordinator(),
        onResyncRequested: {},
        onLanguageChanged: {}
    )
}

#Preview("Dark") {
    RootView(
        dependencyContainer: AppDependencyContainer(environment: .bundled),
        imagePrefetchCoordinator: ImagePrefetchCoordinator(),
        cardSyncCoordinator: CardSyncCoordinator(),
        onResyncRequested: {},
        onLanguageChanged: {}
    )
    .preferredColorScheme(.dark)
}
