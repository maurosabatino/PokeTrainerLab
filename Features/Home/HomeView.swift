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
    @Environment(\.cardTraderWorkspace) private var cardTraderWorkspace
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: HomeViewModel
    @State private var dashboardViewModel = HomeDashboardViewModel()
    @State private var isDiagnosticsPresented = false
    private let logger: AppLogger?
    private let onOpenCollection: () -> Void
    private let onOpenDecks: () -> Void
    private let onLocalSnapshotLoaded: () -> Void
    private let onImportCollection: () -> Void

    init(
        cardRepository: CardRepository,
        deckRepository: DeckRepository,
        dashboardData: any HomeDashboardDataProviding,
        userProfileRepository: any UserProfileRepository,
        banListRepository: (any BanListRepository)? = nil,
        logger: AppLogger? = nil,
        onOpenCollection: @escaping () -> Void = {},
        onOpenDecks: @escaping () -> Void = {},
        onImportCollection: @escaping () -> Void = {},
        onLocalSnapshotLoaded: @escaping () -> Void = {}
    ) {
        _viewModel = State(initialValue: HomeViewModel(
            cardRepository: cardRepository, deckRepository: deckRepository,
            dashboardData: dashboardData, userProfileRepository: userProfileRepository,
            banListRepository: banListRepository, logger: logger
        ))
        self.logger = logger
        self.onOpenCollection = onOpenCollection
        self.onOpenDecks = onOpenDecks
        self.onImportCollection = onImportCollection
        self.onLocalSnapshotLoaded = onLocalSnapshotLoaded
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PTLSpacing.lg) {
                    greeting
                    if let error = viewModel.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(theme.palette.warning)
                    }
                    hero
                    alerts
                    upcomingEvents
                    collectionProgress
                    recentMatches
                    competitiveOverview
                    quickActions
                }
                .padding(.horizontal, PTLSpacing.md)
                .padding(.top, PTLSpacing.sm)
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
            .task { await loadAll() }
            .refreshable { await loadAll() }
            .sheet(isPresented: $isDiagnosticsPresented) {
                HomeDiagnosticsView(viewModel: viewModel)
            }
        }
    }

    private func loadAll() async {
        async let home: Void = viewModel.load()
        async let dashboard: Void = dashboardViewModel.load(dashboardLoadRequest)
        await home
        if !Task.isCancelled {
            PerformanceSignpost.event("Home.LocalSnapshotReady")
            onLocalSnapshotLoaded()
        }
        await dashboard
    }

    private var dashboardLoadRequest: HomeDashboardViewModel.LoadRequest {
        HomeDashboardViewModel.LoadRequest(
            personalEventRepository: calendarWorkspace?.repository,
            matchRepository: competitionRepository,
            priceWatchRepository: priceWatchRepository,
            pricingProvider: cardPricingProvider,
            logger: logger
        )
    }

    private var homeTitle: String {
        switch theme {
        case .studio: L10n.Appearance.studioHome
        case .album: L10n.Appearance.albumHome
        case .arena: L10n.Appearance.arenaHome
        }
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(
                L10n.Home.Dashboard.greeting(
                    period: viewModel.greetingPeriod,
                    name: viewModel.displayName
                )
            )
            .font(PTLTypography.title)
            .foregroundStyle(theme.palette.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.subheadline)
                .foregroundStyle(PTLColors.secondaryText)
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
        .overlay(alignment: .topTrailing) {
            if viewModel.isLoading || dashboardViewModel.isLoading {
                ProgressView().padding(PTLSpacing.md)
            }
        }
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

    private var collectionProgress: some View {
        HomeCollectionProgressSectionView(
            ownedCount: viewModel.totalOwnedCardsCount,
            totalCount: viewModel.totalCardsCount,
            progress: viewModel.overallProgress,
            seriesProgresses: viewModel.seriesProgresses,
            action: onOpenCollection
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
        quickAction(L10n.Appearance.explore, icon: "rectangle.stack", action: onOpenCollection)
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
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .padding(PTLSpacing.md)
                .foregroundStyle(theme.palette.accentText)
                .background(theme.palette.accentSoft, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
