import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI

struct RootView: View {
    @State private var collectionRevision = 0
    @State private var tournamentImportRevision = 0
    @State private var selectedTab: AppTab = .home
    @State private var isCollectionImportPresented = false
    @State private var isOnboardingPresented = false
    private enum AppTab: Hashable { case home, collection, decks, search, settings }
    let dependencyContainer: AppDependencyContainer
    let imagePrefetchCoordinator: ImagePrefetchCoordinator
    let backgroundCardSyncCoordinator: BackgroundCardSyncCoordinator
    let offlineDownloads: OfflineDownloadManager
    let onResyncRequested: () -> Void
    let onLanguageChanged: () -> Void

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                modernTabs
            } else {
                legacyTabs
            }
        }
        .tint(dependencyContainer.appearance.theme.palette.accent)
        .environment(\.cardPricingProvider, dependencyContainer.cardPricingProvider)
        .environment(\.deckNoteRepository, dependencyContainer.deckNoteRepository)
        .environment(\.decklistURLFetcher, dependencyContainer.decklistURLFetcher)
        .environment(\.competitionRepository, dependencyContainer.competitionRepository)
        .environment(\.tournamentWorkspace, TournamentWorkspace(
            repository: dependencyContainer.tournamentRepository,
            cardRepository: dependencyContainer.cardRepository,
            deckRepository: dependencyContainer.deckRepository,
            userProfileRepository: dependencyContainer.userProfileRepository,
            logger: dependencyContainer.logger,
            onDeckImported: { _ in tournamentImportRevision += 1 }
        ))
        .task { await evaluateOnboarding() }
        .sheet(isPresented: $isOnboardingPresented) {
            OnboardingView { action in
                OnboardingCompletionStore().markCompleted()
                isOnboardingPresented = false
                switch action {
                case .importDeck: selectedTab = .decks
                case .openCollection: selectedTab = .collection
                case .explore: selectedTab = .home
                }
            }
        }
        .task {
            await WidgetSnapshotPublisher(
                deckRepository: dependencyContainer.deckRepository,
                matchRepository: dependencyContainer.competitionRepository,
                logger: dependencyContainer.logger
            ).refresh()
        }
        .sheet(isPresented: $isCollectionImportPresented) {
            NavigationStack {
                CollectionImportView(
                    repository: dependencyContainer.makeCollectionImportRepository(),
                    fileLoader: dependencyContainer.makeCollectionImportFileLoader(),
                    language: dependencyContainer.userProfileRepository.load().cardLanguage,
                    logger: dependencyContainer.logger,
                    onImported: { collectionRevision += 1 }
                )
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.Common.ok) { isCollectionImportPresented = false }
                    }
                }
            }
        }
    }

    @available(iOS 18.0, *)
    private var modernTabs: some View {
        TabView(selection: $selectedTab) {
            Tab(L10n.Common.Tab.home, systemImage: "house", value: AppTab.home) {
                homeScreen.id(collectionRevision)
            }
            Tab(L10n.Common.Tab.collection, systemImage: "rectangle.stack", value: AppTab.collection) {
                collectionScreen.id(collectionRevision)
            }
            Tab(L10n.Common.Tab.decks, systemImage: "square.stack.3d.up", value: AppTab.decks) {
                decksScreen.id(collectionRevision)
            }
            Tab(L10n.Common.Tab.search, systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                searchScreen.id(collectionRevision)
            }
            Tab(L10n.Common.Tab.settings, systemImage: "gearshape", value: AppTab.settings) {
                settingsScreen
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }

    private var legacyTabs: some View {
        TabView(selection: $selectedTab) {
            homeScreen.id(collectionRevision)
                .tabItem { Label(L10n.Common.Tab.home, systemImage: "house") }
                .tag(AppTab.home)
            collectionScreen.id(collectionRevision)
                .tabItem { Label(L10n.Common.Tab.collection, systemImage: "rectangle.stack") }
                .tag(AppTab.collection)
            decksScreen.id(collectionRevision)
                .tabItem { Label(L10n.Common.Tab.decks, systemImage: "square.stack.3d.up") }
                .tag(AppTab.decks)
            searchScreen.id(collectionRevision)
                .tabItem { Label(L10n.Common.Tab.search, systemImage: "magnifyingglass") }
                .tag(AppTab.search)
            settingsScreen
                .tabItem { Label(L10n.Common.Tab.settings, systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
    }

    private func evaluateOnboarding() async {
        let store = OnboardingCompletionStore()
        guard !store.hasCompleted else { return }
        let decks = (try? await dependencyContainer.deckRepository.decks()) ?? []
        let ownerships = (try? await dependencyContainer.cardOwnershipRepository.ownerships()) ?? []
        let input = OnboardingGate.Input(
            hasCompletedOnboarding: store.hasCompleted,
            deckCount: decks.count,
            ownedCopiesCount: ownerships.reduce(0) { $0 + $1.copiesCount }
        )
        if OnboardingGate.shouldPresent(input) {
            isOnboardingPresented = true
        } else {
            // Existing user: never show onboarding later either.
            store.markCompleted()
        }
    }

    private var homeScreen: some View {
        HomeView(
            cardRepository: dependencyContainer.cardRepository,
            cardSetRepository: dependencyContainer.cardSetRepository,
            cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
            deckRepository: dependencyContainer.deckRepository,
            dashboardData: dependencyContainer.makeHomeDashboardDataProvider(),
            userProfileRepository: dependencyContainer.userProfileRepository,
            logger: dependencyContainer.logger,
            onOpenCollection: { selectedTab = .collection },
            onOpenDecks: { selectedTab = .decks },
            onImportCollection: { isCollectionImportPresented = true }
        )
    }

    private var collectionScreen: some View {
        CollectionView(
            cardRepository: dependencyContainer.cardRepository,
            cardSetRepository: dependencyContainer.cardSetRepository,
            cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
            deckRepository: dependencyContainer.deckRepository,
            preloadExpansionMetadataUseCase: dependencyContainer.makePreloadExpansionMetadataUseCase(),
            expansionViewPreferencesStore: dependencyContainer.expansionViewPreferencesStore,
            imagePrefetchCoordinator: imagePrefetchCoordinator,
            syncOrchestrator: dependencyContainer.makeCardSyncService(),
            backgroundCardSyncCoordinator: backgroundCardSyncCoordinator,
            language: dependencyContainer.userProfileRepository.load().cardLanguage,
            logger: dependencyContainer.logger
        )
    }

    private var decksScreen: some View {
        DecksView(
            cardRepository: dependencyContainer.cardRepository,
            cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
            deckRepository: dependencyContainer.deckRepository,
            userProfileRepository: dependencyContainer.userProfileRepository,
            tournamentImportRevision: tournamentImportRevision,
            logger: dependencyContainer.logger
        )
    }

    private var searchScreen: some View {
        SearchView(
            cardRepository: dependencyContainer.cardRepository,
            cardSetRepository: dependencyContainer.cardSetRepository,
            cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
            deckRepository: dependencyContainer.deckRepository,
            userProfileRepository: dependencyContainer.userProfileRepository,
            logger: dependencyContainer.logger
        )
    }

    private var settingsScreen: some View {
        SettingsView(
            container: dependencyContainer,
            onLanguageChanged: onLanguageChanged,
            onDatabaseReset: {
                offlineDownloads.reset()
                Task {
                    try? await dependencyContainer.eraseDatabase()
                    dependencyContainer.syncStateRepository.resetSync()
                    onResyncRequested()
                }
            },
            onResyncRequested: onResyncRequested,
            onCollectionImported: { collectionRevision += 1 },
            offlineDownloads: offlineDownloads
        )
    }
}
