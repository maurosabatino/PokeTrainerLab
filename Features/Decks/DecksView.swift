import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabData

struct DecksView: View {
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
            Group {
                if viewModel.isLoading {
                    ProgressView()
                } else if viewModel.decks.isEmpty {
                    emptyState
                } else {
                    deckList
                }
            }
            .navigationTitle("Mazzi")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isImportPresented = true
                    } label: {
                        Label("Importa", systemImage: "square.and.arrow.down")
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
        }
    }

    private var deckList: some View {
        List {
            ForEach(viewModel.decks) { deck in
                NavigationLink {
                    DeckDetailView(
                        deck: deck,
                        cardRepository: cardRepository,
                        cardOwnershipRepository: cardOwnershipRepository,
                        logger: logger
                    )
                } label: {
                    deckRow(deck)
                }
            }
            .onDelete { indexSet in
                Task { [weak viewModel] in
                    guard let viewModel else { return }
                    for index in indexSet {
                        await viewModel.delete(deck: viewModel.decks[index])
                    }
                }
            }
        }
    }

    private func deckRow(_ deck: Deck) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(deck.name)
                .font(.headline)
            Text(verbatim: "\(deck.totalCardsCount) carte · P:\(deck.pokemonCount) T:\(deck.trainerCount) E:\(deck.energyCount)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
