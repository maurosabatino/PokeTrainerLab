import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Pokédex tab: species present in the local catalog, searchable by name or
/// dex number. Species come only from cards declaring a dex number; cards
/// without one are counted in a footer note instead of being guessed.
struct PokedexView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: PokedexViewModel

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        userProfileRepository: (any UserProfileRepository)? = nil,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: PokedexViewModel(
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                userProfileRepository: userProfileRepository,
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
                .navigationTitle(L10n.Pokedex.title)
                .navigationBarTitleDisplayMode(.inline)
                .searchable(
                    text: Bindable(viewModel).searchText,
                    placement: .automatic,
                    prompt: L10n.Pokedex.searchPrompt
                )
                .toolbar { AppTopBarToolbarContent() }
                .task { await viewModel.load() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            PTLStateView(PTLStateContent(kind: .loading, title: L10n.Pokedex.loading))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(appTheme.palette.background)
        } else if let errorMessage = viewModel.errorMessage {
            PTLStateView(
                PTLStateContent(kind: .error, title: L10n.Pokedex.loadError, message: errorMessage)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(appTheme.palette.background)
        } else if let catalog = viewModel.catalog, catalog.species.isEmpty {
            PTLStateView(
                PTLStateContent(
                    kind: .empty,
                    title: L10n.Pokedex.emptyTitle,
                    message: L10n.Pokedex.emptyDescription,
                    systemImage: "book.closed"
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(appTheme.palette.background)
        } else if viewModel.visibleSpecies.isEmpty {
            PTLStateView(
                PTLStateContent(
                    kind: .noResults,
                    title: L10n.Common.noResultsTitle,
                    message: L10n.Common.noResultsMessage(query: viewModel.searchText)
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(appTheme.palette.background)
        } else {
            speciesList
        }
    }

    private var speciesList: some View {
        List {
            ForEach(viewModel.visibleSpecies) { species in
                NavigationLink {
                    PokedexSpeciesDetailView(
                        species: species,
                        catalogSpecies: viewModel.catalog?.species ?? [],
                        cardRepository: cardRepository,
                        cardOwnershipRepository: cardOwnershipRepository,
                        deckRepository: deckRepository,
                        logger: logger
                    )
                } label: {
                    speciesRow(species)
                }
                .listRowBackground(appTheme.palette.surface)
            }
            if let catalog = viewModel.catalog, catalog.pokemonCardsWithoutDexID > 0 {
                Text(L10n.Pokedex.missingDexNote(catalog.pokemonCardsWithoutDexID))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .listRowBackground(appTheme.palette.background)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(appTheme.palette.background)
        .scrollDismissesKeyboard(.interactively)
    }

    private func speciesRow(_ species: PokedexSpecies) -> some View {
        HStack(spacing: PTLSpacing.md) {
            if let card = species.representativeCard {
                CardThumbnailImageView(card: card)
                    .frame(width: 44, height: 61)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(L10n.Pokedex.dexNumberLabel(species.dexID)) · \(species.displayName)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
                Text(L10n.Pokedex.printingsCount(species.printings.count))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                Text(ownedText(species))
                    .font(.caption)
                    .foregroundStyle(
                        species.ownedCopies > 0
                            ? appTheme.palette.successText
                            : appTheme.palette.textSecondary
                    )
            }
            Spacer()
            if species.ownedCopies > 0 {
                PTLOwnershipBadge(copiesCount: species.ownedCopies)
            }
        }
        .padding(.vertical, PTLSpacing.xxs)
        .accessibilityElement(children: .combine)
    }

    private func ownedText(_ species: PokedexSpecies) -> String {
        L10n.Pokedex.ownedSummary(
            ownedPrintings: species.ownedPrintingsCount,
            totalPrintings: species.printings.count,
            copies: species.ownedCopies
        )
    }
}
