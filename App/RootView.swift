import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct RootView: View {
    @State private var collectionRevision = 0
    @State private var tournamentImportRevision = 0
    @State private var selectedTab: AppTab = .home
    @State private var isCollectionImportPresented = false
    @State private var isOnboardingPresented = false
    @State private var pendingDeckPresentation: PendingDeckPresentation?
    @Environment(\.scenePhase) private var scenePhase

    private struct PendingDeckPresentation: Identifiable {
        let deck: Deck
        let draft: MatchRecord?
        var id: UUID { deck.id }
    }
    private enum AppTab: Hashable {
        case home, collection, decks, pokedex, search, settings
    }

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
        .environment(\.banListRepository, dependencyContainer.banListRepository)
        .environment(\.decklistURLFetcher, dependencyContainer.decklistURLFetcher)
        .environment(\.competitionRepository, dependencyContainer.competitionRepository)
        .environment(\.priceWatchRepository, dependencyContainer.priceWatchRepository)
        .environment(\.cardTraderWorkspace, dependencyContainer.cardTraderWorkspace)
        .environment(\.personalCalendarWorkspace, PersonalCalendarWorkspace(
            repository: dependencyContainer.personalEventRepository,
            reminderScheduler: dependencyContainer.personalEventReminderScheduler,
            deckRepository: dependencyContainer.deckRepository,
            logger: dependencyContainer.logger
        ))
        .environment(\.aiCoachingWorkspace, AICoachingWorkspace(
            preferencesRepository: dependencyContainer.aiCoachingPreferencesRepository,
            keyStore: dependencyContainer.aiCoachingKeyStore,
            provider: dependencyContainer.aiCoachingProvider,
            logger: dependencyContainer.logger
        ))
        .environment(\.tournamentWorkspace, TournamentWorkspace(
            repository: dependencyContainer.tournamentRepository,
            cardRepository: dependencyContainer.cardRepository,
            deckRepository: dependencyContainer.deckRepository,
            userProfileRepository: dependencyContainer.userProfileRepository,
            logger: dependencyContainer.logger,
            onDeckImported: { _ in tournamentImportRevision += 1 }
        ))
        .task { await evaluateOnboarding() }
        .task(id: scenePhase) {
            if scenePhase == .active { await consumePendingAppAction() }
        }
        .sheet(item: $pendingDeckPresentation) { presentation in
            if let competition = dependencyContainer.competitionRepository {
                NavigationStack {
                    DeckCompetitionView(
                        deck: presentation.deck,
                        format: dependencyContainer.userProfileRepository.load().competitiveFormat,
                        matchRepository: competition,
                        matchupRepository: competition,
                        variantRepository: dependencyContainer.deckVariantRepository,
                        logger: dependencyContainer.logger,
                        initialMatchDraft: presentation.draft
                    )
                }
            }
        }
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
                personalEventRepository: dependencyContainer.personalEventRepository,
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
            Tab(L10n.Common.Tab.pokedex, systemImage: "book.closed", value: AppTab.pokedex) {
                pokedexScreen.id(collectionRevision)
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
            pokedexScreen.id(collectionRevision)
                .tabItem { Label(L10n.Common.Tab.pokedex, systemImage: "book.closed") }
                .tag(AppTab.pokedex)
            searchScreen.id(collectionRevision)
                .tabItem { Label(L10n.Common.Tab.search, systemImage: "magnifyingglass") }
                .tag(AppTab.search)
            settingsScreen
                .tabItem { Label(L10n.Common.Tab.settings, systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
    }

    /// Siri/Shortcuts hand-off: open the named deck (or first deck) and,
    /// for record-match, present the editor prefilled for confirmation.
    private func consumePendingAppAction() async {
        guard let action = PendingAppActionStore().consume() else { return }
        selectedTab = .decks
        do {
            let decks = try await dependencyContainer.deckRepository.decks()
            let wanted = action.deckName?.normalizedForSearch
            let deck = decks.first { $0.name.normalizedForSearch == wanted }
                ?? decks.sorted { $0.name < $1.name }.first
            guard let deck else { return }
            switch action.kind {
            case .openDeck:
                pendingDeckPresentation = PendingDeckPresentation(deck: deck, draft: nil)
            case .recordMatch:
                let draft = MatchRecord(
                    deckID: deck.id,
                    opponentArchetype: DeckArchetype(name: action.opponentArchetype ?? ""),
                    outcome: MatchOutcome(rawValue: action.outcome ?? "") ?? .win
                )
                pendingDeckPresentation = PendingDeckPresentation(deck: deck, draft: draft)
            }
        } catch {
            dependencyContainer.logger.warning("Pending app action failed: \(error)")
        }
    }

    private func evaluateOnboarding() async {
        let store = OnboardingCompletionStore()
        guard !store.hasCompleted else { return }
        let decks: [Deck]
        let ownerships: [CardOwnership]
        do {
            decks = try await dependencyContainer.deckRepository.decks()
            ownerships = try await dependencyContainer.cardOwnershipRepository.ownerships()
        } catch {
            // A load failure is not an empty library: neither present
            // onboarding nor mark it completed; retry on next launch.
            dependencyContainer.logger.warning("Onboarding gate load failed: \(error)")
            return
        }
        let input = OnboardingGate.Input(
            hasCompletedOnboarding: store.hasCompleted,
            deckCount: decks.count,
            ownedCopiesCount: Int.saturatedSum(ownerships.map { max(0, $0.copiesCount) })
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
            banListRepository: dependencyContainer.banListRepository,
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
            cardSetRepository: dependencyContainer.cardSetRepository,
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
            banListRepository: dependencyContainer.banListRepository,
            personalEventRepository: dependencyContainer.personalEventRepository,
            personalEventReminderScheduler: dependencyContainer.personalEventReminderScheduler,
            logger: dependencyContainer.logger
        )
    }

    private var pokedexScreen: some View {
        PokedexView(
            cardRepository: dependencyContainer.cardRepository,
            cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
            deckRepository: dependencyContainer.deckRepository,
            userProfileRepository: dependencyContainer.userProfileRepository,
            logger: dependencyContainer.logger
        )
    }

    private var settingsScreen: some View {
        SettingsView(
            dependencies: SettingsDependencies(
                deckRepository: dependencyContainer.deckRepository,
                cardRepository: dependencyContainer.cardRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                userProfileRepository: dependencyContainer.userProfileRepository,
                appearance: dependencyContainer.appearance,
                collectionImportRepository: dependencyContainer.makeCollectionImportRepository(),
                fileLoader: dependencyContainer.makeCollectionImportFileLoader(),
                cardSyncService: dependencyContainer.makeCardSyncService(),
                logger: dependencyContainer.logger,
                userDataSyncEngine: dependencyContainer.userDataSyncEngine,
                banListRepository: dependencyContainer.banListRepository,
                aiCoachingWorkspace: AICoachingWorkspace(
                    preferencesRepository: dependencyContainer.aiCoachingPreferencesRepository,
                    keyStore: dependencyContainer.aiCoachingKeyStore,
                    provider: dependencyContainer.aiCoachingProvider,
                    logger: dependencyContainer.logger
                ),
                cardTraderWorkspace: dependencyContainer.cardTraderWorkspace,
                syncStateRepository: dependencyContainer.syncStateRepository,
                imageCache: dependencyContainer.imageDiskCache,
                deckNoteRepository: dependencyContainer.deckNoteRepository,
                competitionBackupRepository: dependencyContainer.competitionBackupRepository
            ),
            onLanguageChanged: onLanguageChanged,
            onDatabaseReset: {
                offlineDownloads.reset()
                Task {
                    do {
                        try await dependencyContainer.eraseDatabase()
                    } catch {
                        dependencyContainer.logger.error("Database reset failed: \(error)")
                    }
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
