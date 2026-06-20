import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabData

struct RootView: View {
    let dependencyContainer: AppDependencyContainer
    let imagePrefetchCoordinator: ImagePrefetchCoordinator
    let backgroundCardSyncCoordinator: BackgroundCardSyncCoordinator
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
                syncOrchestrator: dependencyContainer.makeSyncOrchestrator(),
                backgroundCardSyncCoordinator: backgroundCardSyncCoordinator,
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
                container: dependencyContainer,
                onLanguageChanged: onLanguageChanged,
                onDatabaseReset: {
                    Task {
                        try? await dependencyContainer.eraseDatabase()
                        dependencyContainer.syncStateRepository.resetSync()
                        onResyncRequested()
                    }
                },
                onResyncRequested: onResyncRequested
            )
            .tabItem {
                Label(L10n.Common.Tab.settings, systemImage: "gearshape")
            }
        }
    }
}
