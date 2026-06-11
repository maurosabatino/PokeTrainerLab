import SwiftUI

struct RootView: View {
    let dependencyContainer: AppDependencyContainer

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
        }
    }
}

#Preview("Light") {
    RootView(
        dependencyContainer: AppDependencyContainer(environment: .bundled)
    )
}

#Preview("Dark") {
    RootView(
        dependencyContainer: AppDependencyContainer(environment: .bundled)
    )
    .preferredColorScheme(.dark)
}
