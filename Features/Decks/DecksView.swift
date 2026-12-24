import PokeTrainerLabData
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
                LazyVStack(alignment: .leading, spacing: PTLSpacing.section) {
                    if let error = viewModel.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(appTheme.palette.warning)
                    }
                    if viewModel.isLoading {
                        PTLStateView(PTLStateContent(kind: .loading, title: L10n.Decks.loading))
                            .frame(maxWidth: .infinity, minHeight: 200)
                    } else if let deck = viewModel.decks.first {
                        featuredDeck(deck)
                        if viewModel.decks.count > 1 {
                            deckListGrid
                        }
                    } else {
                        emptyState
                            .padding(.top, PTLSpacing.lg)
                    }
                    deckDestinations
                }
                .padding(.top, PTLSpacing.sm)
                .padding(.horizontal, PTLSpacing.screen)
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
            .onReceive(NotificationCenter.default.publisher(for: .userDataSyncDidApply).receive(on: DispatchQueue.main)) { _ in
                Task { await viewModel.load() }
            }
            .task(id: artworkTaskID) { await loadDeckArtworkIfNeeded() }
        }
    }

}

private extension DecksView {
    private var deckDestinations: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !viewModel.decks.isEmpty {
                NavigationLink {
                    shoppingListScreen
                } label: {
                    destinationLabel(
                        L10n.Decks.Shopping.title, icon: "cart", subtitle: L10n.Decks.Shopping.entrySubtitle
                    )
                }
            }
            if let tournaments {
                NavigationLink {
                    TournamentBrowserView(repository: tournaments.repository, logger: tournaments.logger)
                } label: {
                    destinationLabel(L10n.Tournaments.title, icon: "trophy")
                }
                .accessibilityIdentifier("tournaments.open")
            }
            if let repository = competitionRepository as? PersonalTournamentRepository {
                NavigationLink {
                    PersonalTournamentsView(repository: repository, logger: logger)
                } label: {
                    destinationLabel(L10n.PersonalTournaments.title, icon: "list.number")
                }
                .accessibilityIdentifier("tournaments.personal.open")
            }
            if let leagueDayWorkspace {
                NavigationLink {
                    LeagueDayView(workspace: leagueDayWorkspace)
                } label: {
                    destinationLabel(L10n.LeagueDay.title, icon: "trophy")
                }
                .accessibilityIdentifier("leagueDay.open")
            }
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
                    destinationLabel(L10n.PriceWatch.title, icon: "tag")
                }
                .accessibilityIdentifier("prices.watch.open")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, PTLSpacing.md)
        .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: appTheme.cornerRadius))
    }

    private func destinationLabel(_ title: String, icon: String, subtitle: String? = nil) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            Image(systemName: icon)
                .foregroundStyle(appTheme.palette.accentText)
                .frame(minWidth: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            Spacer(minLength: PTLSpacing.xs)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, PTLSpacing.sm)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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

    private func deckDetail(_ deck: Deck) -> some View {
        DeckDetailView(
            deck: deck,
            cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository,
            banListRepository: banListRepository,
            logger: logger
        ) { _ in
            Task { await viewModel.load() }
        }
    }

    private func featuredDeck(_ deck: Deck) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            DeckMatchHero(
                deck: deck,
                artworkURL: artworkCardByDeckID[deck.id]?.images.front,
                eyebrow: L10n.Appearance.activeDeck
            )
            DeckCompositionStrip(deck: deck)
            if !deck.unresolvedImportLines.isEmpty {
                Label(L10n.Decks.Detail.unresolved(deck.unresolvedImportLines.count), systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.warning)
            }
            NavigationLink {
                deckDetail(deck)
            } label: {
                Label(L10n.Decks.openDeck, systemImage: "arrow.right")
                    .foregroundStyle(appTheme.palette.onAccent)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("decks.featured.open")
            .contextMenu { deleteDeckAction(deck) }
        }
    }

    private func deleteDeckAction(_ deck: Deck) -> some View {
        Button(role: .destructive) {
            Task { await viewModel.delete(deck: deck) }
        } label: {
            Label(L10n.Decks.deleteDeck, systemImage: "trash")
        }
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
            .tint(appTheme.palette.accent)
            .frame(minHeight: 44)
        }
    }

}

private extension DecksView {
    private var deckListGrid: some View {
        LazyVGrid(
            columns: layout == .grid ? PTLCollectionLayout.gridColumns : [GridItem(.flexible())],
            spacing: layout == .grid ? PTLCardGridLayout.rowSpacing : PTLSpacing.md
        ) {
            ForEach(viewModel.decks.dropFirst()) { deck in
                NavigationLink {
                    deckDetail(deck)
                } label: {
                    if layout == .grid {
                        DeckGridCellView(deck: deck, artworkCard: artworkCardByDeckID[deck.id])
                    } else {
                        deckCardRow(deck: deck)
                    }
                }
                .buttonStyle(.plain)
                .contextMenu { deleteDeckAction(deck) }
            }
        }
        .padding(.top, PTLSpacing.xs)
    }

    private func deckCardRow(deck: Deck) -> some View {
        HStack(spacing: PTLSpacing.md) {
            if let artwork = artworkCardByDeckID[deck.id] {
                CardThumbnailImageView(card: artwork)
                    .frame(width: 42, height: 58)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "rectangle.stack")
                    .font(.title3)
                    .foregroundStyle(appTheme.palette.accentText)
                    .frame(width: 42, height: 58)
                    .background(appTheme.palette.accentSoft, in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile))
                    .accessibilityHidden(true)
            }
            deckInformation(deck)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(appTheme.palette.textSecondary)
                .accessibilityHidden(true)
        }
        .padding(PTLSpacing.md)
        .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.cornerRadius, shadow: .none)
        .accessibilityElement(children: .combine)
    }

    /// Batch once per deck snapshot for the hero, grid and list together.
    private var artworkTaskID: [Deck] { viewModel.decks }

    private func loadDeckArtworkIfNeeded() async {
        let decks = artworkTaskID
        guard !decks.isEmpty else {
            artworkCardByDeckID = [:]
            return
        }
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
                let leftMatches = byID[lhs.variantID].map { DeckArtworkNameMatch.matches($0.name, in: deck.name) } ?? false
                let rightMatches = byID[rhs.variantID].map { DeckArtworkNameMatch.matches($0.name, in: deck.name) } ?? false
                if leftMatches != rightMatches { return leftMatches }
                if lhs.quantity != rhs.quantity { return lhs.quantity > rhs.quantity }
                return lhs.variantID < rhs.variantID
            }.compactMap { byID[$0.variantID] }
            return (candidates.first { $0.images.front != nil } ?? candidates.first).map { (deck.id, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    private func deckInformation(_ deck: Deck) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Text(deck.name).font(PTLTypography.headline).foregroundStyle(appTheme.palette.textPrimary)
            Text(verbatim: "\(deck.totalCardsCount) / 60")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(appTheme.palette.textSecondary)
            if !deck.unresolvedImportLines.isEmpty {
                Text(L10n.Decks.Detail.unresolved(deck.unresolvedImportLines.count))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.warning)
            }
            Text(verbatim: "P: \(deck.pokemonCount) · T: \(deck.trainerCount) · E: \(deck.energyCount)")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                .accessibilityLabel(
                    "\(L10n.Decks.Detail.pokemon): \(deck.pokemonCount), "
                    + "\(L10n.Decks.Detail.trainer): \(deck.trainerCount), "
                    + "\(L10n.Decks.Detail.energy): \(deck.energyCount)"
                )
        }
    }
}
