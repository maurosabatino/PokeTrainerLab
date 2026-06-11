import SwiftUI

struct SearchView: View {
    @StateObject private var viewModel: SearchViewModel
    @State private var isFiltersPresented = false

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        logger: AppLogger? = nil
    ) {
        _viewModel = StateObject(
            wrappedValue: SearchViewModel(
                cardRepository: cardRepository,
                logger: logger
            )
        )
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.logger = logger
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Cerca")
                .searchable(
                    text: $viewModel.searchText,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Nome carta, mossa, abilità, set..."
                )
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        filterButton
                    }
                }
                .sheet(isPresented: $isFiltersPresented) {
                    SearchFilterSheet(
                        activeFiltersCount: viewModel.activeFiltersCount,
                        selectedCardType: viewModel.selectedCardType,
                        selectedTags: viewModel.selectedTags,
                        onSelectCardType: viewModel.selectCardType,
                        onToggleTag: viewModel.toggleTag,
                        onResetFilters: viewModel.resetFilters
                    )
                }
                .task { await viewModel.load() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            ProgressView("Caricamento carte...")
        } else if let errorMessage = viewModel.errorMessage {
            ContentUnavailableView(
                "Errore di caricamento",
                systemImage: "wifi.exclamationmark",
                description: Text(errorMessage)
            )
        } else if !viewModel.isSearchActive {
            idleState
        } else if viewModel.results.isEmpty {
            ContentUnavailableView.search(text: viewModel.searchText)
        } else {
            resultsList
        }
    }

    private var idleState: some View {
        ContentUnavailableView(
            "Cerca una carta",
            systemImage: "magnifyingglass",
            description: Text("Digita il nome di una carta, una mossa, un'abilità o il codice set.")
        )
    }

    private var resultsList: some View {
        List(viewModel.results) { card in
            NavigationLink {
                CardDetailView(
                    cardID: card.id,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    logger: logger
                )
            } label: {
                SearchResultRowView(card: card)
            }
        }
        .listStyle(.plain)
        .overlay(alignment: .top) {
            resultsCountBanner
        }
    }

    private var resultsCountBanner: some View {
        Text("\(viewModel.results.count) risultati")
            .font(.caption.weight(.medium))
            .foregroundStyle(PTLColors.secondaryText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, PTLSpacing.xs)
            .background(.regularMaterial)
    }

    private var filterButton: some View {
        Button {
            isFiltersPresented = true
        } label: {
            filterButtonIcon
        }
        .accessibilityLabel(
            viewModel.activeFiltersCount > 0
                ? "\(viewModel.activeFiltersCount) filtri attivi"
                : "Filtri"
        )
    }

    private var filterButtonIcon: some View {
        ZStack(alignment: .topTrailing) {
            Image(
                systemName: viewModel.activeFiltersCount > 0
                    ? "line.3.horizontal.decrease.circle.fill"
                    : "line.3.horizontal.decrease.circle"
            )
            .font(.title3)
            .foregroundStyle(
                viewModel.activeFiltersCount > 0
                    ? PTLColors.accent
                    : PTLColors.primaryText
            )

            if viewModel.activeFiltersCount > 0 {
                Text("\(viewModel.activeFiltersCount)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 16, height: 16)
                    .background(PTLColors.accent)
                    .clipShape(Circle())
                    .offset(x: 7, y: -7)
            }
        }
    }
}

#Preview("Light") {
    SearchView(cardRepository: MockCardRepository())
}

#Preview("Dark") {
    SearchView(cardRepository: MockCardRepository())
        .preferredColorScheme(.dark)
}
