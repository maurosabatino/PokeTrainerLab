import PokeTrainerLabDomain
import SwiftUI

struct HomeView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: HomeViewModel
    @State private var isDiagnosticsPresented = false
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
        logger: AppLogger? = nil,
        onOpenCollection: @escaping () -> Void = {},
        onOpenDecks: @escaping () -> Void = {},
        onImportCollection: @escaping () -> Void = {}
    ) {
        _viewModel = State(initialValue: HomeViewModel(
            cardRepository: cardRepository, cardSetRepository: cardSetRepository,
            cardOwnershipRepository: cardOwnershipRepository, deckRepository: deckRepository,
            dashboardData: dashboardData, userProfileRepository: userProfileRepository,
            logger: logger
        ))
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
                            .foregroundStyle(PTLColors.warning)
                    }
                    switch theme {
                    case .studio:
                        collectionOverview
                        activeDeck
                        competitiveOverview
                        quickActions
                    case .album:
                        featuredAlbum
                        quickActions
                        activeDeck
                        competitiveOverview
                    case .arena:
                        activeDeck
                        missingCards
                        competitiveOverview
                        quickActions
                    }
                }
                .padding(.horizontal, PTLSpacing.md)
                .padding(.top, PTLSpacing.sm)
                .padding(.bottom, PTLSpacing.xl)
                .frame(maxWidth: 780)
                .frame(maxWidth: .infinity)
            }
            .background(theme.palette.background)
            .navigationTitle(homeTitle)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isDiagnosticsPresented = true } label: {
                        Image(systemName: "chart.bar.xaxis")
                    }
                    .accessibilityLabel(L10n.Appearance.diagnostics)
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
            kicker: theme == .album ? L10n.Appearance.collection : L10n.Appearance.nextDeck,
            title: heroTitle,
            subtitle: theme == .album ? viewModel.featuredSet?.name ?? L10n.Appearance.startCollection
                : viewModel.activeDeck?.name ?? L10n.Appearance.startDeck,
            cards: theme == .album ? viewModel.featuredCards : viewModel.featuredDeckCard.map { [$0] } ?? viewModel.featuredCards,
            actionTitle: theme == .album ? L10n.Appearance.explore : L10n.Appearance.openDecks,
            action: theme == .album ? onOpenCollection : onOpenDecks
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
                            .font(.largeTitle.weight(.bold)).monospacedDigit()
                        Text(L10n.Appearance.ownedPrintings).font(.caption).foregroundStyle(PTLColors.secondaryText)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: PTLSpacing.xxs) {
                        Text(viewModel.overallProgress, format: .percent.precision(.fractionLength(0)))
                            .font(.title2.weight(.semibold)).foregroundStyle(theme.palette.accent)
                        Text(L10n.Appearance.loadedCatalog).font(.caption).foregroundStyle(PTLColors.secondaryText)
                    }
                }
            }
        }
    }

    private var featuredAlbum: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            sectionTitle(L10n.Appearance.yourAlbums, action: onOpenCollection)
            Button(action: onOpenCollection) {
                PTLCardContainer {
                    VStack(alignment: .leading, spacing: PTLSpacing.md) {
                        if let set = viewModel.featuredSet {
                            Text(set.name).font(.title3.weight(.semibold))
                            HStack(spacing: PTLSpacing.sm) {
                                ForEach(viewModel.featuredCards) { card in
                                    CardThumbnailImageView(card: card)
                                        .aspectRatio(0.716, contentMode: .fit)
                                        .frame(maxWidth: 140)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        } else {
                            Label(L10n.Appearance.startCollection, systemImage: "rectangle.stack.badge.plus")
                                .padding(.vertical, PTLSpacing.lg)
                        }
                        Label(L10n.Appearance.explore, systemImage: "arrow.right")
                            .font(.subheadline.weight(.medium)).foregroundStyle(theme.palette.accent)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var activeDeck: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            sectionTitle(L10n.Appearance.activeDeck, action: onOpenDecks)
            Button(action: onOpenDecks) {
                PTLCardContainer {
                    HStack(spacing: PTLSpacing.md) {
                        Image(systemName: "square.stack.3d.up")
                            .font(.title2).foregroundStyle(theme.palette.accent)
                            .frame(width: 48, height: 56)
                            .background(theme.palette.tint, in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                            Text(viewModel.activeDeck?.name ?? L10n.Appearance.startDeck).font(.headline)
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
                foreground: PTLColors.success,
                background: PTLColors.success.opacity(0.15)
            )
        } else {
            PTLBadge(
                L10n.Home.validationIssues(viewModel.activeDeckValidationIssues.count),
                foreground: PTLColors.warning,
                background: PTLColors.warning.opacity(0.15)
            )
        }
        let missingCount = viewModel.activeDeckGaps.reduce(0) { $0 + $1.missing }
        if missingCount > 0 {
            PTLBadge(L10n.Appearance.missing(missingCount))
        }
    }

    /// Entry points for deck statistics (roadmap 4.2, v0.4) and the meta
    /// snapshot (roadmap 5.3, v0.5). Neither destination exists yet, so the
    /// rows are explicitly marked as coming soon instead of linking to
    /// placeholder screens or showing simulated data.
    private var competitiveOverview: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.Home.competitiveOverview).font(.headline)
            PTLCardContainer {
                VStack(spacing: PTLSpacing.md) {
                    comingSoonRow(
                        title: L10n.Home.deckStatistics,
                        subtitle: L10n.Home.deckStatisticsComingSoon,
                        icon: "chart.bar"
                    )
                    Divider()
                    comingSoonRow(
                        title: L10n.Home.metaSnapshot,
                        subtitle: L10n.Home.metaSnapshotComingSoon,
                        icon: "trophy"
                    )
                }
            }
        }
    }

    private func comingSoonRow(title: String, subtitle: String, icon: String) -> some View {
        HStack(spacing: PTLSpacing.md) {
            Image(systemName: icon)
                .font(.title3).foregroundStyle(PTLColors.secondaryText)
                .frame(width: 48, height: 56)
                .background(theme.palette.tint, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(PTLColors.secondaryText)
            }
            Spacer(minLength: 0)
            PTLBadge(L10n.Home.comingSoon)
        }
        .accessibilityElement(children: .combine)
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
                                    .font(.caption.weight(.semibold)).foregroundStyle(theme.palette.accent)
                            }
                        }
                    }
                }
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
                .foregroundStyle(theme.palette.accent)
                .background(theme.palette.tint, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        }
        .buttonStyle(.plain)
    }

    private func sectionTitle(_ title: String, action: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Button(action: action) { Image(systemName: "arrow.up.right").font(.subheadline) }
                .accessibilityLabel(title)
        }
    }
}
