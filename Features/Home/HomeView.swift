import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Home B dashboard: greeting, active-deck hero, real alerts, next
/// league carousel, collection progress and latest matches. Catalog
/// and deck data come from `HomeViewModel`; events, matches and
/// watchlist alerts from `HomeDashboardViewModel` over the existing
/// environment repositories. The native toolbar (search + profile
/// avatar, overflow menu) is unchanged: no custom bar is stacked on it.
struct HomeView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.personalCalendarWorkspace) private var calendarWorkspace
    @Environment(\.competitionRepository) private var competitionRepository
    @Environment(\.priceWatchRepository) private var priceWatchRepository
    @Environment(\.cardPricingProvider) private var cardPricingProvider
    @Environment(\.cardPricingRepository) private var cardPricingRepository
    @Environment(\.cardTraderWorkspace) private var cardTraderWorkspace
    @Environment(\.marketplacePreferencesStore) private var marketplaceStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: HomeViewModel
    @State private var dashboardViewModel = HomeDashboardViewModel()
    @State private var isDiagnosticsPresented = false
    @State private var isMyCollectionPresented = false
    /// False until the first local snapshot lands: before that the
    /// dashboard is a shimmer skeleton, never a spinner over empty
    /// sections. Refreshes keep the loaded content on screen.
    @State private var hasLoadedOnce = false
    /// Retained so the watchlist alert can open the watch cards with
    /// artwork and card-detail navigation, like the Decks entry.
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let cardSetRepository: (any CardSetRepository)?
    private let userProfileRepository: any UserProfileRepository
    private let deckRepository: DeckRepository
    private let logger: AppLogger?
    private let onOpenExpansions: () -> Void
    private let onOpenDecks: () -> Void
    private let onLocalSnapshotLoaded: () -> Void
    private let onImportCollection: () -> Void

    init(
        cardRepository: CardRepository,
        deckRepository: DeckRepository,
        dashboardData: any HomeDashboardDataProviding,
        userProfileRepository: any UserProfileRepository,
        banListRepository: (any BanListRepository)? = nil,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        cardSetRepository: (any CardSetRepository)? = nil,
        logger: AppLogger? = nil,
        onOpenExpansions: @escaping () -> Void = {},
        onOpenDecks: @escaping () -> Void = {},
        onImportCollection: @escaping () -> Void = {},
        onLocalSnapshotLoaded: @escaping () -> Void = {}
    ) {
        _viewModel = State(initialValue: HomeViewModel(
            cardRepository: cardRepository, deckRepository: deckRepository,
            dashboardData: dashboardData, userProfileRepository: userProfileRepository,
            banListRepository: banListRepository, logger: logger
        ))
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.cardSetRepository = cardSetRepository
        self.userProfileRepository = userProfileRepository
        self.deckRepository = deckRepository
        self.logger = logger
        self.onOpenExpansions = onOpenExpansions
        self.onOpenDecks = onOpenDecks
        self.onImportCollection = onImportCollection
        self.onLocalSnapshotLoaded = onLocalSnapshotLoaded
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PTLSpacing.section) {
                    greeting
                    myCollectionEntry
                    quickActions
                    if let error = viewModel.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(theme.palette.warning)
                    }
                    if hasLoadedOnce {
                        hero
                        alerts
                        upcomingEvents
                        collectionProgress
                        recentMatches
                        competitiveOverview
                    } else {
                        loadingSkeleton
                    }
                }
                .padding(.horizontal, PTLSpacing.screen)
                .padding(.top, PTLSpacing.md)
                .padding(.bottom, PTLSpacing.xl)
                .frame(maxWidth: 780)
                .frame(maxWidth: .infinity)
            }
            .background(theme.palette.background)
            .navigationTitle(homeTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppTopBarToolbarContent()
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    AppOverflowMenu {
                        Button { isDiagnosticsPresented = true } label: {
                            Label(L10n.Appearance.diagnostics, systemImage: "chart.bar.xaxis")
                        }
                    }
                }
            }
            .navigationDestination(isPresented: $isMyCollectionPresented) {
                if let cardOwnershipRepository {
                    MyCollectionView(
                        cardRepository: cardRepository,
                        cardOwnershipRepository: cardOwnershipRepository,
                        cardSetRepository: cardSetRepository,
                        cardPricingRepository: cardPricingRepository,
                        deckRepository: deckRepository,
                        preferredLanguage: userProfileRepository.load().cardLanguage,
                        logger: logger
                    )
                }
            }
            .task { await loadAll() }
            .onReceive(NotificationCenter.default.publisher(for: .userDataSyncDidApply).receive(on: DispatchQueue.main)) { _ in
                Task { await loadAll() }
            }
            .refreshable { await loadAll() }
            .sheet(isPresented: $isDiagnosticsPresented) {
                HomeDiagnosticsView(viewModel: viewModel)
            }
        }
    }

    private func loadAll() async {
        async let home: Void = viewModel.load()
        async let dashboard: Void = dashboardViewModel.load(dashboardLoadRequest)
        async let collectionArtwork: Void = viewModel.loadCollectionArtwork(from: cardOwnershipRepository)
        await home
        if !Task.isCancelled { hasLoadedOnce = true }
        if !Task.isCancelled {
            PerformanceSignpost.event("Home.LocalSnapshotReady")
            onLocalSnapshotLoaded()
        }
        _ = await (dashboard, collectionArtwork)
    }

    private var dashboardLoadRequest: HomeDashboardViewModel.LoadRequest {
        HomeDashboardViewModel.LoadRequest(
            personalEventRepository: calendarWorkspace?.repository,
            matchRepository: competitionRepository,
            priceWatchRepository: priceWatchRepository,
            pricingProvider: cardPricingProvider,
            logger: logger,
            marketplacePreferences: marketplaceStore?.preferences ?? .default
        )
    }

    private var homeTitle: String { theme.homeTitle }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(
                L10n.Home.Dashboard.greeting(
                    period: viewModel.greetingPeriod,
                    name: viewModel.displayName
                )
            )
            .font(.title.weight(.semibold))
            .foregroundStyle(theme.palette.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.subheadline)
                .foregroundStyle(theme.palette.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("home.greeting")
    }

    private var hero: some View {
        HomeActiveDeckHeroView(
            deck: viewModel.activeDeck,
            mainCard: viewModel.featuredDeckCard,
            ownedCount: viewModel.activeDeckOwnedCount,
            totalCount: viewModel.activeDeckTotalCount,
            format: viewModel.activeDeckValidationFormat,
            isValid: viewModel.isActiveDeckValid,
            validationIssueCount: viewModel.activeDeckValidationIssues.count,
            missingCopies: missingSummary.copies,
            action: onOpenDecks
        )
    }

    private var loadingSkeleton: some View {
        VStack(spacing: PTLSpacing.sm) {
            ForEach(0 ..< 4, id: \.self) { _ in
                PTLSkeletonCard()
            }
        }
        .accessibilityHidden(true)
    }

    private var missingSummary: HomeMissingSummary {
        HomeDashboardBuilder.missingSummary(gaps: viewModel.activeDeckGaps)
    }

    private var alerts: some View {
        HomeAlertsSectionView(
            gaps: viewModel.activeDeckGaps,
            missing: missingSummary,
            watchAlerts: dashboardViewModel.summary.watchAlerts,
            watchlistChecked: dashboardViewModel.summary.watchlistChecked,
            watchlistUnavailable: dashboardViewModel.watchlistUnavailable,
            priceWatchRepository: priceWatchRepository,
            cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository,
            pricingProvider: cardPricingProvider,
            cardTraderWorkspace: cardTraderWorkspace,
            logger: logger,
            onOpenDecks: onOpenDecks
        )
    }

    private var upcomingEvents: some View {
        HomeUpcomingEventsSectionView(
            events: dashboardViewModel.summary.upcomingEvents,
            isUnavailable: dashboardViewModel.eventsUnavailable,
            calendarWorkspace: calendarWorkspace
        )
    }

    @ViewBuilder
    private var myCollectionEntry: some View {
        if cardOwnershipRepository != nil {
            HomeCollectionHeroView(
                artwork: viewModel.collectionArtwork,
                owned: viewModel.totalOwnedCardsCount,
                total: viewModel.totalCardsCount
            ) { isMyCollectionPresented = true }
        }
    }

    private var collectionProgress: some View {
        HomeCollectionProgressSectionView(
            ownedCount: viewModel.totalOwnedCardsCount,
            totalCount: viewModel.totalCardsCount,
            progress: viewModel.overallProgress,
            seriesProgresses: viewModel.seriesProgresses,
            showsOwnedCount: cardOwnershipRepository == nil,
            action: {
                if cardOwnershipRepository != nil { isMyCollectionPresented = true } else { onOpenExpansions() }
            }
        )
    }

    private var recentMatches: some View {
        HomeRecentMatchesSectionView(
            recentMatches: dashboardViewModel.summary.recentMatches,
            trendPoints: dashboardViewModel.summary.trendPoints,
            statistics: dashboardViewModel.summary.recentStatistics,
            isUnavailable: dashboardViewModel.matchesUnavailable
        )
    }

    private var competitiveOverview: some View {
        HomeCompetitionOverview(
            deck: viewModel.activeDeck,
            format: viewModel.activeDeckValidationFormat,
            logger: logger
        )
    }

    @ViewBuilder
    private var quickActions: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: PTLSpacing.sm) { actions }
        } else {
            HStack(spacing: PTLSpacing.sm) { actions }
        }
    }

    @ViewBuilder
    private var actions: some View {
        quickAction(L10n.Common.Tab.expansions, icon: "square.stack", action: onOpenExpansions)
        quickAction(
            L10n.CollectionImport.title,
            icon: "square.and.arrow.down",
            action: onImportCollection
        )
    }

    private func quickAction(
        _ title: String, icon: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: PTLSpacing.sm) {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundStyle(theme.palette.accentText)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(theme.palette.textPrimary)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.palette.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PTLSpacing.sm)
            .padding(.vertical, PTLSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(theme.palette.surface, in: RoundedRectangle(cornerRadius: theme.gridCardRadius))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
