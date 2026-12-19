import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// All printings of one species, grouped by printing (set + collector
/// number) with their physical variants and ownership. Thumbnails are the
/// catalog card images; no official species artwork is used.
struct PokedexSpeciesDetailView: View {
    @Environment(\.appTheme) private var appTheme

    let species: PokedexSpecies
    /// Species present in the local catalog, for evolution-chain
    /// links. Nil when the entry point does not know the full catalog
    /// (global search): evolution stages then stay unlinked without
    /// claiming they are absent from the catalog.
    private let catalogSpecies: [PokedexSpecies]?
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        species: PokedexSpecies,
        catalogSpecies: [PokedexSpecies]? = nil,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        logger: AppLogger? = nil
    ) {
        self.species = species
        self.catalogSpecies = catalogSpecies
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.logger = logger
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                header
                PokedexEnrichmentSection(
                    species: species,
                    catalogSpecies: catalogSpecies,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    logger: logger
                )
                Text(L10n.Pokedex.printingsTitle)
                    .font(PTLTypography.headline)
                    .foregroundStyle(appTheme.palette.accent)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 150), spacing: PTLSpacing.md)],
                    spacing: PTLSpacing.md
                ) {
                    ForEach(species.printings) { printing in
                        NavigationLink {
                            cardDetail(printing)
                        } label: {
                            printingCell(printing)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(PTLSpacing.md)
            .padding(.bottom, PTLSpacing.lg)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background(appTheme.palette.background)
        .navigationTitle(species.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        PTLCardContainer {
            HStack(spacing: PTLSpacing.md) {
                if let card = species.representativeCard {
                    CardThumbnailImageView(card: card)
                        .frame(width: 72, height: 100)
                }
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    Text(verbatim: L10n.Pokedex.dexNumberLabel(species.dexID))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(appTheme.palette.accentText)
                        .padding(.horizontal, PTLSpacing.xs)
                        .padding(.vertical, PTLSpacing.xxs)
                        .background(appTheme.palette.accentSoft, in: Capsule())
                    Text(species.displayName)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(appTheme.palette.textPrimary)
                    Text(L10n.Pokedex.printingsCount(species.printings.count))
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    Text(ownedText)
                        .font(.subheadline)
                        .foregroundStyle(
                            species.ownedCopies > 0
                                ? appTheme.palette.successText
                                : appTheme.palette.textSecondary
                        )
                }
                Spacer()
            }
        }
    }

    private var ownedText: String {
        L10n.Pokedex.ownedSummary(
            ownedPrintings: species.ownedPrintingsCount,
            totalPrintings: species.printings.count,
            copies: species.ownedCopies
        )
    }

    private func printingCell(_ printing: PokedexPrinting) -> some View {
        let card = printing.representative
        return VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            CardThumbnailImageView(card: card)
                .aspectRatio(0.716, contentMode: .fit)
            Text(card.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .lineLimit(2)
            Text(verbatim: "\(setLabel(card)) · \(card.collectorNumber.full)")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            if printing.variants.count > 1 {
                Text(L10n.Pokedex.variantsCount(printing.variants.count))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if printing.ownedCopies > 0 {
                PTLOwnershipBadge(copiesCount: printing.ownedCopies)
            } else {
                Text(L10n.Pokedex.notOwned)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        .padding(PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            appTheme.palette.surface,
            in: RoundedRectangle(cornerRadius: appTheme.gridCardRadius)
        )
    }

    private func setLabel(_ card: PokemonCard) -> String {
        card.setAbbreviation.isEmpty ? card.setCode.uppercased() : card.setAbbreviation
    }

    private func cardDetail(_ printing: PokedexPrinting) -> some View {
        let card = printing.representative
        return CardDetailView(
            cardID: card.id,
            cardLanguage: card.language,
            variants: printing.variants,
            cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository,
            logger: logger
        )
    }
}

/// Entry from a card detail ("Vedi nel Pokédex"): loads the catalog and
/// resolves the species, or says honestly that it is not in the local
/// catalog yet (e.g. dex numbers not synced) instead of showing a guess.
struct PokedexSpeciesLoaderView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: PokedexViewModel

    private let dexID: Int
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        dexID: Int,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        preferredLanguage: CardLanguage? = nil,
        logger: AppLogger? = nil
    ) {
        self.dexID = dexID
        _viewModel = State(
            initialValue: PokedexViewModel(
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                preferredLanguage: preferredLanguage,
                logger: logger
            )
        )
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.logger = logger
    }

    var body: some View {
        Group {
            if let species = viewModel.species(dexID: dexID) {
                PokedexSpeciesDetailView(
                    species: species,
                    catalogSpecies: viewModel.catalog?.species ?? [],
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    logger: logger
                )
            } else if viewModel.isLoading || viewModel.catalog == nil, viewModel.errorMessage == nil {
                PTLStateView(PTLStateContent(kind: .loading, title: L10n.Pokedex.loading))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(appTheme.palette.background)
            } else {
                PTLStateView(
                    PTLStateContent(
                        kind: .empty,
                        title: L10n.Pokedex.speciesUnavailableTitle,
                        message: L10n.Pokedex.speciesUnavailableDescription,
                        systemImage: "book.closed"
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(appTheme.palette.background)
            }
        }
        .navigationTitle(L10n.Pokedex.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
    }
}

#Preview {
    let card = TestPreviewFactory.card()
    let species = PokedexSpecies(
        dexID: 1,
        displayName: card.name,
        searchableNames: [card.name],
        printings: [
            PokedexPrinting(id: "preview", representative: card, variants: [card], ownedCopies: 2)
        ]
    )
    NavigationStack {
        PokedexSpeciesDetailView(species: species, cardRepository: PreviewCardRepository(card: card))
    }
}

/// Preview-only repository returning the fixture card.
private struct PreviewCardRepository: CardRepository {
    let card: PokemonCard

    func cards() async throws -> [PokemonCard] { [card] }
    func cards(set: CardSet) async throws -> [PokemonCard] { [card] }
    func card(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard { card }
    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard] {
        [card]
    }
    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard] { [card] }
    func cards(setAbbreviation: String, collectorNumber: String, language: CardLanguage) async throws -> [PokemonCard] {
        [card]
    }
}
