import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct RootView: View {
    @State private var collectionRevision = 0
    @State private var tournamentImportRevision = 0
    @State private var selectedTab: AppTab = .home
    @State private var isCollectionImportPresented = false
    @State private var isSearchPresented = false
    @State private var isProfilePresented = false
    @State private var isOnboardingPresented = false
    @State private var pendingDeckPresentation: PendingDeckPresentation?
    @Environment(\.scenePhase) private var scenePhase

    private struct PendingDeckPresentation: Identifiable {
        let deck: Deck
        let draft: MatchRecord?
        var id: UUID { deck.id }
    }

    private enum AppTab: Hashable, CaseIterable {
        case home, collection, decks, pokedex

        var title: String {
            switch self {
            case .home: L10n.Common.Tab.home
            case .collection: L10n.Common.Tab.expansions
            case .decks: L10n.Common.Tab.decks
            case .pokedex: L10n.Common.Tab.pokedex
            }
        }

        var systemImage: String {
            switch self {
            case .home: "house"
            case .collection: "rectangle.stack"
            case .decks: "square.stack.3d.up"
            case .pokedex: "book.closed"
            }
        }
    }
    let dependencyContainer: AppDependencyContainer
    let imagePrefetchCoordinator: ImagePrefetchCoordinator
    let backgroundCardSyncCoordinator: BackgroundCardSyncCoordinator
    let offlineDownloads: OfflineDownloadManager
    let onResyncRequested: () -> Void
    let onLanguageChanged: () -> Void
    var onHomeReady: () -> Void = {}

    var body: some View {
        tabs
        .environment(\.appTopBarActions, AppTopBarActions(
            openSearch: { isSearchPresented = true },
            openProfile: { isProfilePresented = true },
            avatarInitial: avatarInitial
        ))
        .environment(\.deckNoteRepository, dependencyContainer.deckNoteRepository)
        .environment(\.banListRepository, dependencyContainer.banListRepository)
        .environment(\.userProfileRepository, dependencyContainer.userProfileRepository)
        .environment(\.decklistURLFetcher, dependencyContainer.decklistURLFetcher)
        .environment(\.competitionRepository, dependencyContainer.competitionRepository)
        .environment(\.deepCollectionRepository, dependencyContainer.deepCollectionRepository)
        .environment(\.cardPricingRepository, dependencyContainer.cardPricingRepository)
        .environment(\.pokedexEnrichmentRepository, dependencyContainer.pokedexEnrichmentRepository)
        .environment(\.personalCalendarWorkspace, PersonalCalendarWorkspace(
            repository: dependencyContainer.personalEventRepository,
            reminderScheduler: dependencyContainer.personalEventReminderScheduler,
            deckRepository: dependencyContainer.deckRepository,
            logger: dependencyContainer.logger
        ))
        .environment(\.leagueDayWorkspace, LeagueDayWorkspace(
            repository: dependencyContainer.leagueDayRepository,
            deckRepository: dependencyContainer.deckRepository,
            variantRepository: dependencyContainer.deckVariantRepository,
            matchRepository: dependencyContainer.competitionRepository,
            personalEventRepository: dependencyContainer.personalEventRepository,
            cardRepository: dependencyContainer.cardRepository,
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
                AppThemeEnvironment(appearance: dependencyContainer.appearance) {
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
        }
        .sheet(isPresented: $isOnboardingPresented) {
            AppThemeEnvironment(appearance: dependencyContainer.appearance) {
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
        }
        .sheet(isPresented: $isSearchPresented) {
            AppThemeEnvironment(appearance: dependencyContainer.appearance) {
                searchScreen
            }
        }
        .sheet(isPresented: $isProfilePresented) {
            AppThemeEnvironment(appearance: dependencyContainer.appearance) {
            NavigationStack {
                profileScreen
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button {
                                isProfilePresented = false
                            } label: {
                                Image(systemName: "xmark")
                            }
                            .accessibilityLabel(L10n.Common.cancel)
                        }
                    }
            }
            }
            .task { await offlineDownloads.refreshCacheStats() }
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
            AppThemeEnvironment(appearance: dependencyContainer.appearance) {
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
        // Apply marketplace dependencies outside the root sheets, so
        // Search → card uses the same lookup as the catalog tab.
        .environment(\.cardPricingProvider, dependencyContainer.cardPricingProvider)
        .environment(\.priceWatchRepository, dependencyContainer.priceWatchRepository)
        .environment(\.cardTraderWorkspace, dependencyContainer.cardTraderWorkspace)
        .environment(
            \.marketplacePreferencesStore,
            dependencyContainer.marketplacePreferencesStore
        )
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            Tab(L10n.Common.Tab.home, systemImage: "house", value: AppTab.home) {
                homeScreen.id(collectionRevision)
            }
            Tab(L10n.Common.Tab.expansions, systemImage: "square.stack", value: AppTab.collection) {
                collectionScreen.id(collectionRevision)
            }
            Tab(L10n.Common.Tab.decks, systemImage: "square.stack.3d.up", value: AppTab.decks) {
                decksScreen.id(collectionRevision)
            }
            Tab(L10n.Common.Tab.pokedex, systemImage: "book.closed", value: AppTab.pokedex) {
                pokedexScreen.id(collectionRevision)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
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
            deckRepository: dependencyContainer.deckRepository,
            dashboardData: dependencyContainer.makeHomeDashboardDataProvider(),
            userProfileRepository: dependencyContainer.userProfileRepository,
            banListRepository: dependencyContainer.banListRepository,
            cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
            cardSetRepository: dependencyContainer.cardSetRepository,
            logger: dependencyContainer.logger,
            onOpenExpansions: { selectedTab = .collection },
            onOpenDecks: { selectedTab = .decks },
            onImportCollection: { isCollectionImportPresented = true },
            onLocalSnapshotLoaded: onHomeReady
        )
    }

    private var collectionScreen: some View {
        CollectionView(
            cardRepository: dependencyContainer.cardRepository,
            cardSetRepository: dependencyContainer.cardSetRepository,
            pocketRepository: BundledPocketCatalogRepository(),
            cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
            deckRepository: dependencyContainer.deckRepository,
            preloadExpansionMetadataUseCase: dependencyContainer.makePreloadExpansionMetadataUseCase(),
            expansionViewPreferencesStore: dependencyContainer.expansionViewPreferencesStore,
            imagePrefetchCoordinator: imagePrefetchCoordinator,
            syncOrchestrator: dependencyContainer.makeCardSyncService(),
            backgroundCardSyncCoordinator: backgroundCardSyncCoordinator,
            offlineDownloads: offlineDownloads,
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
            banListRepository: dependencyContainer.banListRepository,
            personalEventRepository: dependencyContainer.personalEventRepository,
            personalEventReminderScheduler: dependencyContainer.personalEventReminderScheduler,
            logger: dependencyContainer.logger,
            offlineDownloads: offlineDownloads,
            onClose: { isSearchPresented = false }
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

    private var avatarInitial: String {
        let name = dependencyContainer.userProfileRepository.load().displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return name.first.map { String($0).uppercased() } ?? ""
    }

    private var profileScreen: some View {
        ProfileView(
            dependencies: ProfileDependencies(
                userProfileRepository: dependencyContainer.userProfileRepository,
                dashboardData: dependencyContainer.makeHomeDashboardDataProvider(),
                deckRepository: dependencyContainer.deckRepository,
                matchRepository: dependencyContainer.competitionRepository,
                cardRepository: dependencyContainer.cardRepository,
                cardSetRepository: dependencyContainer.cardSetRepository,
                cardOwnershipRepository: dependencyContainer.cardOwnershipRepository,
                cardPricingRepository: dependencyContainer.cardPricingRepository,
                priceWatchRepository: dependencyContainer.priceWatchRepository,
                pricingProvider: dependencyContainer.cardPricingProvider,
                personalEventRepository: dependencyContainer.personalEventRepository,
                systemStatus: profileSystemStatus,
                logger: dependencyContainer.logger,
                marketplacePreferencesRepository:
                    dependencyContainer.marketplacePreferencesRepository
            ),
            actions: ProfileNavigationActions(
                openDecks: {
                    isProfilePresented = false
                    selectedTab = .decks
                },
                openCollection: {
                    isProfilePresented = false
                    selectedTab = .collection
                },
                openHome: {
                    isProfilePresented = false
                    selectedTab = .home
                }
            )
        ) {
            settingsScreen
        }
    }

    private var profileSystemStatus: ProfileSystemStatus {
        let aiPreferences = dependencyContainer.aiCoachingPreferencesRepository.load()
        let aiHasKey = (try? dependencyContainer.aiCoachingKeyStore
            .loadAPIKey(for: aiPreferences.providerKind)) != nil
        let cardTraderPreferences =
            dependencyContainer.cardTraderPreferencesRepository.load()
        let cardTraderHasToken =
            (try? dependencyContainer.cardTraderTokenStore.loadToken()) != nil
        return ProfileSystemStatus(
            syncCompleted: dependencyContainer.syncStateRepository.isSyncCompleted,
            backupAvailable: true,
            cardTrader: integrationState(
                isEnabled: cardTraderPreferences.isEnabled,
                hasKey: cardTraderHasToken
            ),
            gemini: integrationState(
                isEnabled: aiPreferences.isEnabled,
                hasKey: aiHasKey
            ),
            imageCacheBytes: offlineDownloads.cacheStats?.totalBytes
        )
    }

    private func integrationState(
        isEnabled: Bool,
        hasKey: Bool
    ) -> ProfileIntegrationState {
        if !isEnabled { return .off }
        return hasKey ? .connected : .enabledWithoutKey
    }

    private var settingsScreen: some View {
        SettingsView(
            dependencies: SettingsDependencies(
                deckRepository: dependencyContainer.deckRepository,
                cardRepository: dependencyContainer.cardRepository,
                cardSetRepository: dependencyContainer.cardSetRepository,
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
                marketplacePreferencesStore: dependencyContainer.marketplacePreferencesStore,
                syncStateRepository: dependencyContainer.syncStateRepository,
                imagePipeline: dependencyContainer.imagePipeline,
                deckNoteRepository: dependencyContainer.deckNoteRepository,
                competitionBackupRepository: dependencyContainer.competitionBackupRepository,
                deepCollectionRepository: dependencyContainer.deepCollectionRepository
            ),
            onLanguageChanged: onLanguageChanged,
            onDatabaseReset: {
                offlineDownloads.reset()
                Task {
                    do {
                        try await dependencyContainer.eraseDatabase()
                    } catch {
                        dependencyContainer.logger.error("Database reset failed: \(error)")
                        return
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
