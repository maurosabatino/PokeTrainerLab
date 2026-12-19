import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct HomeView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.personalCalendarWorkspace) private var calendarWorkspace
    @State private var nextPersonalEvent: PersonalEvent?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: HomeViewModel
    @State private var isDiagnosticsPresented = false
    private let logger: AppLogger?
    private let onOpenCollection: () -> Void
    private let onOpenDecks: () -> Void
    private let onImportCollection: () -> Void

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        deckRepository: DeckRepository,
        dashboardData: any HomeDashboardDataProviding,
        userProfileRepository: any UserProfileRepository,
        banListRepository: (any BanListRepository)? = nil,
        logger: AppLogger? = nil,
        onOpenCollection: @escaping () -> Void = {},
        onOpenDecks: @escaping () -> Void = {},
        onImportCollection: @escaping () -> Void = {}
    ) {
        _viewModel = State(initialValue: HomeViewModel(
            cardRepository: cardRepository, cardSetRepository: cardSetRepository,
            cardOwnershipRepository: cardOwnershipRepository, deckRepository: deckRepository,
            dashboardData: dashboardData, userProfileRepository: userProfileRepository,
            banListRepository: banListRepository, logger: logger
        ))
        self.logger = logger
        self.onOpenCollection = onOpenCollection
        self.onOpenDecks = onOpenDecks
        self.onImportCollection = onImportCollection
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PTLSpacing.lg) {
                    hero
                    if let error = viewModel.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(theme.palette.warning)
                    }
                    // Themes are modes: same structure and order in every theme.
                    collectionOverview
                    activeDeck
                    missingCards
                    competitiveOverview
                    personalCalendar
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
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { isDiagnosticsPresented = true } label: {
                            Label(L10n.Appearance.diagnostics, systemImage: "chart.bar.xaxis")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel(L10n.Common.moreActions)
                }
            }
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
            .sheet(isPresented: $isDiagnosticsPresented) { HomeDiagnosticsView(viewModel: viewModel) }
        }
    }

    private var homeTitle: String {
        switch theme {
        case .studio: L10n.Appearance.studioHome
        case .album: L10n.Appearance.albumHome
        case .arena: L10n.Appearance.arenaHome
        }
    }

    private var hero: some View {
        HomeHeroView(
            kicker: L10n.Appearance.nextDeck,
            title: heroTitle,
            subtitle: viewModel.activeDeck?.name ?? L10n.Appearance.startDeck,
            cards: viewModel.featuredDeckCard.map { [$0] } ?? viewModel.featuredCards,
            actionTitle: L10n.Appearance.openDecks,
            action: onOpenDecks
        )
        .overlay(alignment: .topTrailing) {
            if viewModel.isLoading {
                ProgressView().padding(PTLSpacing.md)
            }
        }
    }

    private var heroTitle: String {
        switch theme {
        case .studio: L10n.Appearance.studioHero
        case .album: L10n.Appearance.albumHero
        case .arena: viewModel.activeDeck == nil ? L10n.Appearance.arenaHero : L10n.Appearance
            .missing(viewModel.activeDeckGaps.reduce(0) { $0 + $1.missing })
        }
    }

    private var collectionOverview: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            sectionTitle(L10n.Appearance.collection, action: onOpenCollection)
            PTLCardContainer {
                HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.md) {
                    VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                        Text(viewModel.totalOwnedCardsCount, format: .number)
                            .font(PTLTypography.metric).monospacedDigit()
                        Text(L10n.Appearance.ownedPrintings).font(.caption).foregroundStyle(PTLColors.secondaryText)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: PTLSpacing.xxs) {
                        Text(viewModel.overallProgress, format: .percent.precision(.fractionLength(0)))
                            .font(PTLTypography.metricSmall).foregroundStyle(theme.palette.accentText)
                        Text(L10n.Appearance.loadedCatalog).font(.caption).foregroundStyle(PTLColors.secondaryText)
                    }
                }
            }
        }
    }

    private var activeDeck: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            sectionTitle(L10n.Appearance.activeDeck, action: onOpenDecks)
            Button(action: onOpenDecks) {
                PTLCardContainer {
                    HStack(spacing: PTLSpacing.md) {
                        Image(systemName: "square.stack.3d.up")
                            .font(.title2).foregroundStyle(theme.palette.accentText)
                            .frame(width: 48, height: 56)
                            .background(theme.palette.accentSoft, in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile))
                        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                            Text(viewModel.activeDeck?.name ?? L10n.Appearance.startDeck).font(PTLTypography.headline)
                            if viewModel.activeDeck != nil {
                                Text(verbatim: "\(viewModel.activeDeckOwnedCount) / \(viewModel.activeDeckTotalCount)")
                                    .font(.subheadline.monospacedDigit()).foregroundStyle(PTLColors.secondaryText)
                                ProgressView(
                                    value: Double(viewModel.activeDeckOwnedCount),
                                    total: Double(max(1, viewModel.activeDeckTotalCount))
                                )
                                .tint(theme.palette.accent)
                                validationBadges
                            } else {
                                Text(L10n.Appearance.openDecks).font(.caption).foregroundStyle(PTLColors.secondaryText)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(PTLColors.secondaryText)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var validationBadges: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PTLSpacing.xs) { badges }
            VStack(alignment: .leading, spacing: PTLSpacing.xs) { badges }
        }
    }

    @ViewBuilder
    private var badges: some View {
        PTLBadge(viewModel.activeDeckValidationFormat.displayName)
        if viewModel.isActiveDeckValid {
            PTLBadge(
                L10n.Decks.Detail.validDeck,
                foreground: theme.palette.successText,
                background: theme.palette.successSoft
            )
        } else {
            PTLBadge(
                L10n.Home.validationIssues(viewModel.activeDeckValidationIssues.count),
                foreground: theme.palette.warning,
                background: theme.palette.warningSoft
            )
        }
        let missingCount = viewModel.activeDeckGaps.reduce(0) { $0 + $1.missing }
        if missingCount > 0 {
            PTLBadge(L10n.Appearance.missing(missingCount))
        }
    }

    private var competitiveOverview: some View {
        HomeCompetitionOverview(
            deck: viewModel.activeDeck, format: viewModel.activeDeckValidationFormat, logger: logger
        )
    }

    @ViewBuilder
    private var missingCards: some View {
        if !viewModel.activeDeckGaps.isEmpty {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                sectionTitle(L10n.Appearance.findOrTrade, action: onOpenDecks)
                PTLCardContainer {
                    VStack(spacing: PTLSpacing.md) {
                        ForEach(Array(viewModel.activeDeckGaps.prefix(4).enumerated()), id: \.offset) { index, gap in
                            if index > 0 {
                                Divider()
                            }
                            HStack {
                                Text(gap.name).font(.subheadline)
                                Spacer()
                                Text(L10n.Appearance.missing(gap.missing))
                                    .font(PTLTypography.captionSemibold).foregroundStyle(theme.palette.accentText)
                            }
                        }
                    }
                }
            }
        }
    }

    /// Personal league/tournament calendar entry with the next recorded
    /// event, when one exists. Nothing is shown as scheduled unless the
    /// player created it.
    @ViewBuilder
    private var personalCalendar: some View {
        if let calendarWorkspace {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Text(L10n.Calendar.title).font(PTLTypography.headline)
                NavigationLink {
                    PersonalCalendarView(
                        repository: calendarWorkspace.repository,
                        reminderScheduler: calendarWorkspace.reminderScheduler,
                        deckRepository: calendarWorkspace.deckRepository,
                        logger: calendarWorkspace.logger
                    )
                } label: {
                    PTLCardContainer {
                        HStack(spacing: PTLSpacing.md) {
                            Image(systemName: "calendar")
                                .font(.title2).foregroundStyle(theme.palette.accentText)
                                .frame(width: 48, height: 56)
                                .background(
                                    theme.palette.accentSoft,
                                    in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                                )
                            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                                if let nextPersonalEvent {
                                    Text(L10n.Calendar.nextEvent)
                                        .font(.caption)
                                        .foregroundStyle(PTLColors.secondaryText)
                                    Text(nextPersonalEvent.title).font(PTLTypography.headline)
                                    Text(
                                        nextPersonalEvent.startsAt,
                                        format: .dateTime.day().month().year().hour().minute()
                                    )
                                    .font(.subheadline)
                                    .foregroundStyle(PTLColors.secondaryText)
                                } else {
                                    Text(L10n.Calendar.title).font(PTLTypography.headline)
                                    Text(L10n.Calendar.entrySubtitle)
                                        .font(.subheadline)
                                        .foregroundStyle(PTLColors.secondaryText)
                                }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption).foregroundStyle(PTLColors.secondaryText)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.calendar")
            }
            .task {
                let events = (try? await calendarWorkspace.repository.events()) ?? []
                nextPersonalEvent = PlanEventRemindersUseCase()
                    .nextEvent(events: events, now: Date())
            }
        }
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
        quickAction(L10n.CollectionImport.title, icon: "square.and.arrow.down", action: onImportCollection)
    }

    private func quickAction(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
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

    private func sectionTitle(_ title: String, action: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(PTLTypography.headline)
            Spacer()
            Button(action: action) {
                Image(systemName: "arrow.up.right").font(.subheadline)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(title)
        }
    }
}
