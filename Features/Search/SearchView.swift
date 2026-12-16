import PokeTrainerLabDomain
import SwiftUI

struct SearchView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: SearchViewModel
    @State private var isFiltersPresented = false

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: SearchViewModel(
                cardRepository: cardRepository,
                logger: logger
            )
        )
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.logger = logger
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Cerca")
                .searchable(
                    text: Bindable(viewModel).searchText,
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
                        selectedFormatFilter: viewModel.selectedFormatFilter,
                        onSelectCardType: viewModel.selectCardType,
                        onToggleTag: viewModel.toggleTag,
                        onSelectFormatFilter: viewModel.selectFormatFilter,
                        onResetFilters: viewModel.resetFilters
                    )
                }
                .task { await viewModel.load() }
                .task(id: viewModel.criteria) { await viewModel.updateResults() }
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
            description: Text(L10n.Search.idleDescription)
        )
    }

    private var resultsList: some View {
        Group {
            if appTheme == .album {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135))], spacing: PTLSpacing.md) {
                        ForEach(viewModel.results) { card in
                            NavigationLink { cardDetail(card) } label: {
                                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                                    CardThumbnailImageView(card: card)
                                        .aspectRatio(0.716, contentMode: .fit)
                                    Text(card.name).font(.subheadline.weight(.semibold)).foregroundStyle(PTLColors.primaryText)
                                    Text(verbatim: "\(card.setCode) · \(card.collectorNumber.full)")
                                        .font(.caption).foregroundStyle(PTLColors.secondaryText)
                                }
                                .padding(PTLSpacing.sm)
                                .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: 18))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(PTLSpacing.md)
                }
            } else {
                List(viewModel.results) { card in
                    NavigationLink { cardDetail(card) } label: { SearchResultRowView(card: card) }
                        .listRowBackground(appTheme.palette.surface)
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .background(appTheme.palette.background)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) { resultsCountBanner }
    }

    private func cardDetail(_ card: PokemonCard) -> some View {
        CardDetailView(
            cardID: card.id, cardLanguage: card.language, cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository, deckRepository: deckRepository, logger: logger
        )
    }

    private var resultsCountBanner: some View {
        Text(verbatim: "\(viewModel.results.count) risultati")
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
                    ? PTLColors.accent(for: appTheme)
                    : PTLColors.primaryText
            )

            if viewModel.activeFiltersCount > 0 {
                Text(viewModel.activeFiltersCount, format: .number)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(PTLColors.selectedSegmentText)
                    .frame(width: 16, height: 16)
                    .background(PTLColors.accent(for: appTheme))
                    .clipShape(Circle())
                    .offset(x: 7, y: -7)
            }
        }
    }
}
