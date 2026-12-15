import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI

struct DecksView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: DecksViewModel
    @State private var isImportPresented = false

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository
    private let userProfileRepository: any UserProfileRepository
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository,
        userProfileRepository: any UserProfileRepository = UserDefaultsUserProfileRepository(),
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
        self.logger = logger
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PTLSpacing.md) {
                    if viewModel.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 200)
                    } else if viewModel.decks.isEmpty {
                        emptyState
                            .padding(.top, PTLSpacing.xxl)
                    } else {
                        shoppingListEntry
                        deckListGrid
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, PTLSpacing.xl)
            }
            .background(appTheme.palette.background)
            .navigationTitle("I Miei Mazzi")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    NavigationLink {
                        shoppingListScreen
                    } label: {
                        Label(L10n.Decks.Shopping.title, systemImage: "cart")
                            .foregroundStyle(PTLColors.accent(for: appTheme))
                    }
                    Button {
                        isImportPresented = true
                    } label: {
                        Label("Importa", systemImage: "square.and.arrow.down")
                            .foregroundStyle(PTLColors.accent(for: appTheme))
                    }
                }
            }
            .sheet(isPresented: $isImportPresented) {
                DeckImportView(
                    cardRepository: cardRepository,
                    deckRepository: deckRepository,
                    userProfileRepository: userProfileRepository,
                    logger: logger
                ) { deck in
                    viewModel.deckAdded(deck)
                }
            }
            .task { await viewModel.load() }
        }
    }

    private var shoppingListScreen: some View {
        ShoppingListView(
            cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository,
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
                    .background(appTheme.palette.tint, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    Text(L10n.Decks.Shopping.title)
                        .font(.headline)
                        .foregroundStyle(PTLColors.primaryText)
                    Text(L10n.Decks.Shopping.entrySubtitle)
                        .font(.caption)
                        .foregroundStyle(PTLColors.secondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(PTLColors.secondaryText)
            }
            .padding(PTLSpacing.md)
            .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: appTheme.cornerRadius))
        }
        .buttonStyle(.plain)
        .padding(.top, PTLSpacing.xs)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Nessun mazzo", systemImage: "rectangle.stack.badge.plus")
        } description: {
            Text(L10n.Decks.emptyDescription)
        } actions: {
            Button("Importa mazzo") {
                isImportPresented = true
            }
            .buttonStyle(.borderedProminent)
            .tint(PTLColors.accent(for: appTheme))
        }
    }

    private var deckListGrid: some View {
        LazyVGrid(
            columns: appTheme == .album ? [GridItem(.adaptive(minimum: 240))] : [GridItem(.flexible())],
            spacing: PTLSpacing.md
        ) {
            ForEach(Array(viewModel.decks.enumerated()), id: \.element.id) { index, deck in
                NavigationLink {
                    DeckDetailView(
                        deck: deck,
                        cardRepository: cardRepository,
                        cardOwnershipRepository: cardOwnershipRepository,
                        logger: logger
                    )
                } label: {
                    deckCardRow(deck: deck, index: index + 1)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(role: .destructive) {
                        Task {
                            await viewModel.delete(deck: deck)
                        }
                    } label: {
                        Label("Elimina Mazzo", systemImage: "trash")
                    }
                }
            }
        }
        .padding(.top, PTLSpacing.xs)
    }

    private func deckCardRow(deck: Deck, index _: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            if appTheme == .album {
                VStack(alignment: .leading, spacing: PTLSpacing.md) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.largeTitle.weight(.light))
                        .foregroundStyle(appTheme.palette.accent)
                        .frame(maxWidth: .infinity, minHeight: 90)
                        .background(appTheme.palette.tint, in: RoundedRectangle(cornerRadius: 18))
                    deckInformation(deck)
                }
            } else {
                HStack(spacing: PTLSpacing.md) {
                    Image(systemName: appTheme == .arena ? "bolt.shield" : "square.stack.3d.up")
                        .font(.title2).foregroundStyle(appTheme.palette.accent)
                        .frame(width: 46, height: 56)
                        .background(appTheme.palette.tint, in: RoundedRectangle(cornerRadius: 12))
                    deckInformation(deck)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(PTLColors.secondaryText)
                }
            }
        }
        .padding(PTLSpacing.md)
        .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: appTheme.cornerRadius))
    }

    private func deckInformation(_ deck: Deck) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Text(deck.name).font(.headline).foregroundStyle(PTLColors.primaryText)
            Text(deck.totalCardsCount, format: .number)
                .font(.title2.weight(.semibold)).monospacedDigit().foregroundStyle(appTheme.palette.accent)
            Text(verbatim: "P: \(deck.pokemonCount) · T: \(deck.trainerCount) · E: \(deck.energyCount)")
                .font(.caption).foregroundStyle(PTLColors.secondaryText)
        }
    }
}
