import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct DecksView: View {
    @Environment(\.tournamentWorkspace) private var tournaments
    @Environment(\.decklistURLFetcher) private var decklistURLFetcher
    @Environment(\.banListRepository) private var banListRepository
    @Environment(\.cardPricingProvider) private var cardPricingProvider
    @Environment(\.competitionRepository) private var competitionRepository
    @Environment(\.priceWatchRepository) private var priceWatchRepository
    @Environment(\.leagueDayWorkspace) private var leagueDayWorkspace
    @Environment(\.cardTraderWorkspace) private var cardTraderWorkspace
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: DecksViewModel
    @State private var isImportPresented = false
    @State private var isNewDeckPresented = false
    @State private var newDeckName = ""
    @PTLStoredLayout("decks") private var layout
    @State private var artworkCardByDeckID: [UUID: CardSummary] = [:]

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository
    private let userProfileRepository: any UserProfileRepository
    private let tournamentImportRevision: Int
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository,
        userProfileRepository: any UserProfileRepository,
        tournamentImportRevision: Int = 0,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: DecksViewModel(
                deckRepository: deckRepository,
                logger: logger
            )
        )
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.userProfileRepository = userProfileRepository
        self.tournamentImportRevision = tournamentImportRevision
        self.logger = logger
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PTLSpacing.md) {
                    if let tournaments {
                        NavigationLink {
                            TournamentBrowserView(repository: tournaments.repository, logger: tournaments.logger)
                        } label: {
                            Label(L10n.Tournaments.title, systemImage: "trophy")
                                .font(PTLTypography.headline)
                                .foregroundStyle(appTheme.palette.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .padding(PTLSpacing.md)
                                .ptlCardSurface(
                                    background: appTheme.palette.surface,
                                    cornerRadius: appTheme.cornerRadius
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("tournaments.open")
                    }
                    personalStandingsEntry
                    leagueDayEntry
                    priceWatchEntry
                    if viewModel.isLoading {
                        PTLStateView(PTLStateContent(kind: .loading, title: L10n.Decks.loading))
                            .frame(maxWidth: .infinity, minHeight: 200)
                    } else if viewModel.decks.isEmpty {
                        emptyState
                            .padding(.top, PTLSpacing.xxl)
                    } else {
                        shoppingListEntry
                        deckListGrid
                    }
                }
                .padding(
                    .horizontal,
                    layout == .grid ? PTLCardGridLayout.screenInset : PTLSpacing.md
                )
                .padding(.bottom, PTLSpacing.xl)
            }
            .background(appTheme.palette.background)
            .navigationTitle(L10n.Decks.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppTopBarToolbarContent()
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    AppOverflowMenu {
                        Button {
                            isNewDeckPresented = true
                        } label: {
                            Label(L10n.Decks.Create.newDeck, systemImage: "plus")
                        }
                        Button {
                            isImportPresented = true
                        } label: {
                            Label(L10n.Decks.importAction, systemImage: "square.and.arrow.down")
                        }
                        NavigationLink {
                            shoppingListScreen
                        } label: {
                            Label(L10n.Decks.Shopping.title, systemImage: "cart")
                        }
                        Divider()
                        PTLLayoutPicker(
                            layout: $layout,
                            viewLabel: L10n.Common.view,
                            listLabel: L10n.Common.layoutList,
                            gridLabel: L10n.Common.layoutGrid
                        )
                    }
                }
            }
            .alert(L10n.Decks.Create.newDeck, isPresented: $isNewDeckPresented) {
                TextField(L10n.Decks.Create.namePlaceholder, text: $newDeckName)
                Button(L10n.Decks.Create.cancel, role: .cancel) {
                    newDeckName = ""
                }
                Button(L10n.Decks.Create.create) {
                    let name = newDeckName
                    newDeckName = ""
                    Task { await viewModel.createDeck(name: name) }
                }
            }
            .sheet(isPresented: $isImportPresented) {
                DeckImportView(
                    cardRepository: cardRepository,
                    deckRepository: deckRepository,
                    userProfileRepository: userProfileRepository,
                    decklistURLFetcher: decklistURLFetcher,
                    logger: logger
                ) { deck in
                    viewModel.deckAdded(deck)
                }
            }
            .task(id: tournamentImportRevision) { await viewModel.load() }
            .task(id: artworkTaskID) { await loadDeckArtworkIfNeeded() }
        }
    }

    @ViewBuilder
    private var personalStandingsEntry: some View {
        if let repository = competitionRepository as? PersonalTournamentRepository {
            NavigationLink {
                PersonalTournamentsView(repository: repository, logger: logger)
            } label: {
                Label(L10n.PersonalTournaments.title, systemImage: "list.number")
                    .font(PTLTypography.headline)
                    .foregroundStyle(appTheme.palette.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(PTLSpacing.md)
                    .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.cornerRadius)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tournaments.personal.open")
        }
    }

    @ViewBuilder
    private var leagueDayEntry: some View {
        if let leagueDayWorkspace {
            NavigationLink {
                LeagueDayView(workspace: leagueDayWorkspace)
            } label: {
                Label(L10n.LeagueDay.title, systemImage: "trophy")
                    .font(PTLTypography.headline)
                    .foregroundStyle(appTheme.palette.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(PTLSpacing.md)
                    .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.cornerRadius)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("leagueDay.open")
        }
    }

    @ViewBuilder
    private var priceWatchEntry: some View {
        if let priceWatchRepository {
            NavigationLink {
                PriceWatchView(
                    repository: priceWatchRepository,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    pricingProvider: cardPricingProvider,
                    cardTraderWorkspace: cardTraderWorkspace,
                    logger: logger
                )
            } label: {
                Label(L10n.PriceWatch.title, systemImage: "tag")
                    .font(PTLTypography.headline)
                    .foregroundStyle(appTheme.palette.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(PTLSpacing.md)
                    .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.cornerRadius)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("prices.watch.open")
        }
    }

    private var shoppingListScreen: some View {
        ShoppingListView(
            cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository,
            pricingProvider: cardPricingProvider,
            cardTraderWorkspace: cardTraderWorkspace,
            logger: logger
        )
    }

    private var shoppingListEntry: some View {
        NavigationLink {
            shoppingListScreen
        } label: {
            HStack(spacing: PTLSpacing.md) {
                Image(systemName: "cart")
                    .font(.title2)
                    .foregroundStyle(appTheme.palette.accent)
                    .frame(width: 46, height: 56)
                    .background(appTheme.palette.accentSoft, in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile))
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    Text(L10n.Decks.Shopping.title)
                        .font(.headline)
                        .foregroundStyle(appTheme.palette.textPrimary)
                    Text(L10n.Decks.Shopping.entrySubtitle)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(appTheme.palette.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(PTLSpacing.md)
            .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.cornerRadius)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .padding(.top, PTLSpacing.xs)
    }

    private var emptyState: some View {
        VStack(spacing: PTLSpacing.sm) {
            PTLStateView(
                PTLStateContent(
                    kind: .empty,
                    title: L10n.Decks.emptyTitle,
                    message: L10n.Decks.emptyDescription,
                    systemImage: "rectangle.stack.badge.plus",
                    actionTitle: L10n.Decks.Create.newDeck
                )
            ) {
                isNewDeckPresented = true
            }
            Button(L10n.Decks.importDeck) {
                isImportPresented = true
            }
            .buttonStyle(.bordered)
            .tint(appTheme.palette.accent(for: appTheme))
            .frame(minHeight: 44)
        }
    }

    private var deckListGrid: some View {
        LazyVGrid(
            columns: layout == .grid ? PTLCollectionLayout.gridColumns : [GridItem(.flexible())],
            spacing: layout == .grid ? PTLCardGridLayout.rowSpacing : PTLSpacing.md
        ) {
            ForEach(Array(viewModel.decks.enumerated()), id: \.element.id) { index, deck in
                NavigationLink {
                    DeckDetailView(
                        deck: deck,
                        cardRepository: cardRepository,
                        cardOwnershipRepository: cardOwnershipRepository,
                        deckRepository: deckRepository,
                        banListRepository: banListRepository,
                        logger: logger
                    ) { updatedDeck in
                        viewModel.deckAdded(updatedDeck)
                    }
                } label: {
                    if layout == .grid {
                        DeckGridCellView(deck: deck, artworkCard: artworkCardByDeckID[deck.id])
                    } else {
                        deckCardRow(deck: deck, index: index + 1)
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(role: .destructive) {
                        Task {
                            await viewModel.delete(deck: deck)
                        }
                    } label: {
                        Label(L10n.Decks.deleteDeck, systemImage: "trash")
                    }
                }
            }
        }
        .padding(.top, PTLSpacing.xs)
    }

    private func deckCardRow(deck: Deck, index _: Int) -> some View {
        HStack(spacing: PTLSpacing.md) {
            Image(systemName: "square.stack.3d.up")
                .font(.title2).foregroundStyle(appTheme.palette.accentText)
                .frame(width: 46, height: 56)
                .background(
                    appTheme.palette.accentSoft,
                    in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                )
            deckInformation(deck)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(appTheme.palette.textSecondary)
                .accessibilityHidden(true)
        }
        .padding(PTLSpacing.md)
        .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.cornerRadius, shadow: .gridCell)
        .accessibilityElement(children: .combine)
    }

    /// Reloads artwork when the grid is selected and whenever the deck
    /// set changes (decks may still be loading on first appearance).
    private var artworkTaskID: [Deck]? {
        layout == .grid ? viewModel.decks : nil
    }

    private func loadDeckArtworkIfNeeded() async {
        guard let decks = artworkTaskID, !decks.isEmpty else { return }
        do {
            let result = try await Self.loadArtwork(decks: decks, repository: cardRepository)
            guard !Task.isCancelled, artworkTaskID == decks else { return }
            artworkCardByDeckID = result
        } catch is CancellationError {
            // The layout or deck list changed.
        } catch {
            logger?.error("Failed loading deck artwork for grid: \(error)")
        }
    }

    private nonisolated static func loadArtwork(
        decks: [Deck], repository: CardRepository
    ) async throws -> [UUID: CardSummary] {
        let interval = PerformanceSignpost.begin("Decks.Artwork")
        defer { PerformanceSignpost.end("Decks.Artwork", interval) }
        let wanted = Set(decks.flatMap { $0.cards.map(\.variantID) })
        let cards = try await repository.cardSummaries(variantIDs: Array(wanted))
        try Task.checkCancellation()
        let byID = Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Dictionary(decks.compactMap { deck in
            let candidates = deck.cards.sorted { lhs, rhs in
                let lhsIsPokemon = lhs.section == .pokemon
                let rhsIsPokemon = rhs.section == .pokemon
                if lhsIsPokemon != rhsIsPokemon { return lhsIsPokemon }
                return lhs.quantity > rhs.quantity
            }.compactMap { byID[$0.variantID] }
            return (candidates.first { $0.images.front != nil } ?? candidates.first).map { (deck.id, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    private func deckInformation(_ deck: Deck) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Text(deck.name).font(PTLTypography.headline).foregroundStyle(appTheme.palette.textPrimary)
            Text(deck.totalCardsCount, format: .number)
                .font(PTLTypography.metricSmall).monospacedDigit().foregroundStyle(appTheme.palette.accentText)
            Text(verbatim: "P: \(deck.pokemonCount) · T: \(deck.trainerCount) · E: \(deck.energyCount)")
                .font(.caption).foregroundStyle(appTheme.palette.textSecondary)
        }
    }
}
