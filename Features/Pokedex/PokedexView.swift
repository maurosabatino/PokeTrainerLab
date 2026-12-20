import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Pokédex tab: species present in the local catalog, searchable by name or
/// dex number and filterable by generation (derived from dex ranges, no
/// fetch). Rows show official artwork derived from the dex number — only
/// rendered cells load an image, through the disk cache; types are not
/// shown here because they would need a per-species PokéAPI fetch, they
/// appear in the detail. Species come only from cards declaring a dex
/// number; cards without one are counted in a footer note, not guessed.
struct PokedexView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: PokedexViewModel
    @PTLStoredLayout("pokedex") private var layout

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
                snapshotStore: .applicationSupport(),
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
                .toolbar {
                    AppTopBarToolbarContent()
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        AppOverflowMenu {
                            PTLLayoutPicker(
                                layout: $layout,
                                viewLabel: L10n.Common.view,
                                listLabel: L10n.Common.layoutList,
                                gridLabel: L10n.Common.layoutGrid
                            )
                        }
                    }
                }
                .task { await viewModel.load() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.catalog == nil, viewModel.errorMessage == nil {
            // No snapshot to show yet: shimmer skeleton grid in the
            // shape of the mosaic, not a spinner over an empty screen.
            skeletonGrid
        } else if let errorMessage = viewModel.errorMessage, viewModel.catalog == nil {
            PTLStateView(
                PTLStateContent(kind: .error, title: L10n.Pokedex.loadError, message: errorMessage)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(appTheme.palette.background)
        } else if let catalog = viewModel.catalog, catalog.species.isEmpty, viewModel.isLoading {
            // Empty snapshot while the refresh runs: do not claim the
            // Pokédex is empty before the fresh catalog lands.
            skeletonGrid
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
                    message: viewModel.searchText.isEmpty
                        ? L10n.Pokedex.generationFilterEmpty
                        : L10n.Common.noResultsMessage(query: viewModel.searchText)
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(appTheme.palette.background)
        } else {
            speciesList
        }
    }

    /// First opening with no snapshot: species-shaped shimmer cells in
    /// the current layout, so the screen already has the mosaic's
    /// shape while the catalog builds.
    private var skeletonGrid: some View {
        ScrollView {
            if layout == .grid {
                LazyVGrid(columns: PTLCollectionLayout.gridColumns, spacing: PTLCardGridLayout.rowSpacing) {
                    ForEach(0 ..< 12, id: \.self) { _ in
                        PokedexSkeletonCell()
                    }
                }
                // One shimmer sweep over the whole skeleton grid,
                // not one looping animation per cell (slice J).
                .ptlShimmer()
                .padding(PTLCardGridLayout.screenInset)
            } else {
                LazyVStack(spacing: PTLSpacing.md) {
                    ForEach(0 ..< 8, id: \.self) { _ in
                        PTLSkeletonCard()
                    }
                }
                .padding(PTLSpacing.md)
            }
        }
        .background(appTheme.palette.background)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.Pokedex.loading)
    }

    /// One scroll view and one lazy grid for both presentations, the
    /// Collection/Decks pattern: toggling list/mosaic only changes the
    /// columns and the cell content, so scroll position and cell
    /// identity survive instead of the branch swap destroying both
    /// (performance audit 2026-12-19).
    private var speciesList: some View {
        VStack(spacing: 0) {
            if viewModel.availableGenerations.count > 1 {
                generationFilterBar
            }
            ScrollView {
                LazyVGrid(
                    columns: layout == .grid
                        ? PTLCollectionLayout.gridColumns
                        : [GridItem(.flexible())],
                    spacing: layout == .grid ? PTLCardGridLayout.rowSpacing : PTLSpacing.md
                ) {
                    ForEach(viewModel.visibleSpecies) { species in
                        NavigationLink {
                            speciesDetail(species)
                        } label: {
                            speciesCell(species)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(layout == .grid ? PTLCardGridLayout.screenInset : PTLSpacing.md)
                if let catalog = viewModel.catalog, catalog.pokemonCardsWithoutDexID > 0 {
                    Text(L10n.Pokedex.missingDexNote(catalog.pokemonCardsWithoutDexID))
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, PTLSpacing.md)
                        .padding(.bottom, PTLSpacing.md)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(appTheme.palette.background)
    }

    private func speciesDetail(_ species: PokedexSpecies) -> some View {
        PokedexSpeciesDetailView(
            species: species,
            catalogSpecies: viewModel.catalog?.species ?? [],
            catalogViewModel: viewModel,
            cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository,
            logger: logger
        )
    }

    @ViewBuilder
    private func speciesCell(_ species: PokedexSpecies) -> some View {
        if layout == .grid {
            PokedexGridCellView(species: species)
        } else {
            HStack(spacing: PTLSpacing.sm) {
                speciesRow(species)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PTLSpacing.md)
            .padding(.vertical, PTLSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                appTheme.palette.surface,
                in: RoundedRectangle(cornerRadius: appTheme.cornerRadius)
            )
        }
    }

    /// Native filter chips (not a second toolbar): All + the
    /// generations actually present in the local catalog.
    private var generationFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PTLSpacing.xs) {
                generationChip(generation: nil, label: L10n.Pokedex.allGenerations)
                ForEach(viewModel.availableGenerations, id: \.self) { generation in
                    generationChip(
                        generation: generation,
                        label: PokedexGeneration.romanNumeral(generation)
                            .map(L10n.Pokedex.generation) ?? L10n.Pokedex.allGenerations
                    )
                }
            }
            .padding(.horizontal, PTLSpacing.md)
            .padding(.vertical, PTLSpacing.xs)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.Pokedex.generationFilterTitle)
    }

    private func generationChip(generation: Int?, label: String) -> some View {
        let isSelected = viewModel.selectedGeneration == generation
        return Button {
            viewModel.selectedGeneration = generation
        } label: {
            Text(label)
                .font(PTLTypography.chip)
                .foregroundStyle(
                    isSelected ? appTheme.palette.onAccent : appTheme.palette.textPrimary
                )
                .padding(.horizontal, PTLSpacing.md)
                .frame(minHeight: 44)
                .background(
                    isSelected ? appTheme.palette.accent : appTheme.palette.surfaceMuted,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func speciesRow(_ species: PokedexSpecies) -> some View {
        HStack(spacing: PTLSpacing.md) {
            PokedexArtworkView(
                artwork: species.artwork,
                presentation: .lightweight,
                fallbackCard: species.representativeCard
            )
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(L10n.Pokedex.dexNumberLabel(species.dexID)) · \(species.displayName)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
                Text(verbatim: generationAndPrintings(species))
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

    private func generationAndPrintings(_ species: PokedexSpecies) -> String {
        let printings = L10n.Pokedex.printingsCount(species.printingsCount)
        guard let generation = species.generation,
              let roman = PokedexGeneration.romanNumeral(generation) else { return printings }
        return "\(L10n.Pokedex.generation(roman)) · \(printings)"
    }

    private func ownedText(_ species: PokedexSpecies) -> String {
        L10n.Pokedex.ownedSummary(
            ownedPrintings: species.ownedPrintingsCount,
            totalPrintings: species.printingsCount,
            copies: species.ownedCopies
        )
    }
}

/// Species-shaped placeholder cell (artwork, dex number, name, badge)
/// matching `PokedexGridCellView` geometry so the mosaic does not
/// jump when the catalog lands. Static itself: the parent grid
/// carries the single shimmer sweep (slice J).
private struct PokedexSkeletonCell: View {
    @Environment(\.appTheme) private var appTheme

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            RoundedRectangle(cornerRadius: appTheme.gridCardRadius)
                .fill(appTheme.palette.surfaceMuted)
                .frame(maxWidth: .infinity)
                .frame(height: PTLCardGridLayout.speciesArtworkHeight)
            placeholderLine(width: 44, height: 10)
            placeholderLine(width: nil, height: 28)
            placeholderLine(width: 64, height: 20)
            placeholderLine(width: nil, height: 20)
        }
        .padding(PTLSpacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            appTheme.palette.surface,
            in: RoundedRectangle(cornerRadius: appTheme.gridCardRadius)
        )
        .redacted(reason: .placeholder)
    }

    private func placeholderLine(width: CGFloat?, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: PTLSpacing.xxs)
            .fill(appTheme.palette.surfaceMuted)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}
