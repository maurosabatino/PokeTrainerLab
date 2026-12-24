import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Pokédex sheet for one species: artwork hero (gradient by primary
/// type), PokéAPI enrichment (description, evolution, base stats,
/// forms) and every TCGDex printing with ownership. The hero artwork
/// is derived from the dex number immediately and upgraded to the
/// payload-declared URLs once enrichment loads; offline it falls back
/// to sprite, then to the representative card image.
struct PokedexSpeciesDetailView: View {
    @Environment(\.userProfileRepository) private var userProfileRepository
    @Environment(\.appTheme) private var appTheme
    @Environment(\.pokedexEnrichmentRepository) private var enrichmentRepository
    /// Linked printings were a mosaic before the toggle existed, so the
    /// stored choice defaults to grid to keep the current presentation.
    @State private var presentation: ExpansionPresentation
    @State private var binderPage = 0
    @State private var isPresentationSheetPresented = false
    private let presentationStore = ExpansionPresentationStore()
    @State private var enrichmentViewModel: PokedexEnrichmentViewModel

    /// Species as handed over by the entry point; may be summary-only
    /// (launch snapshot, no printings yet). `resolvedSpecies` swaps in
    /// the fresh entry as soon as the catalog refresh lands.
    let species: PokedexSpecies
    /// Species present in the local catalog, for evolution-chain
    /// links. Nil when the entry point does not know the full catalog
    /// (global search): evolution stages then stay unlinked without
    /// claiming they are absent from the catalog.
    private let catalogSpecies: [PokedexSpecies]?
    /// Owning catalog view model when the entry point has one
    /// (Pokédex tab, card-detail loader): observing it lets a
    /// summary-only detail pick up its printings when the background
    /// refresh replaces the snapshot, instead of staying empty.
    private let catalogViewModel: PokedexViewModel?
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        species: PokedexSpecies,
        catalogSpecies: [PokedexSpecies]? = nil,
        catalogViewModel: PokedexViewModel? = nil,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        logger: AppLogger? = nil
    ) {
        let saved = presentationStore.load(scope: "pokedexLinkedCards")
        _presentation = State(initialValue: saved)
        _binderPage = State(initialValue: saved.binder.rememberPage
            ? presentationStore.page(scope: "pokedexLinkedCards.\(species.dexID)") : 0)
        self.species = species
        self.catalogSpecies = catalogSpecies
        self.catalogViewModel = catalogViewModel
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.logger = logger
        _enrichmentViewModel = State(
            initialValue: PokedexEnrichmentViewModel(dexID: species.dexID, logger: logger)
        )
    }

    private var enrichment: PokedexSpeciesEnrichment? { enrichmentViewModel.enrichment }

    /// Fresh catalog entry for this dex number once the refresh has
    /// landed (printings included); the handed-over species until then.
    private var resolvedSpecies: PokedexSpecies {
        catalogViewModel?.species(dexID: species.dexID) ?? species
    }

    private var resolvedCatalogSpecies: [PokedexSpecies]? {
        catalogViewModel?.catalog?.species ?? catalogSpecies
    }

    /// Summary-only and the refresh that would bring the printings is
    /// still expected: shimmer, do not claim there are none.
    private var printingsRefreshPending: Bool {
        guard let catalogViewModel else { return false }
        return catalogViewModel.isLoading
            || (catalogViewModel.isShowingSnapshot
                && !catalogViewModel.hasLoadedFreshCatalog
                && !catalogViewModel.refreshFailed)
    }

    private var languageCode: String {
        Bundle.main.preferredLocalizations.first ?? "en"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                header
                PokedexEnrichmentSection(
                    viewModel: enrichmentViewModel,
                    species: resolvedSpecies,
                    catalogSpecies: resolvedCatalogSpecies,
                    catalogViewModel: catalogViewModel,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    logger: logger
                )
                HStack {
                    Text(L10n.Pokedex.printingsTitle)
                        .font(PTLTypography.headline)
                        .foregroundStyle(appTheme.palette.accent)
                    Spacer()
                    Menu {
                        Picker(L10n.Common.view, selection: $presentation.layout) {
                            ForEach(ExpansionCardLayout.allCases, id: \.self) { mode in
                                Text(ExpansionPresentationText.title(mode)).tag(mode)
                            }
                        }
                        Button {
                            isPresentationSheetPresented = true
                        } label: {
                            Label(String(localized: "expansion.presentation.title"), systemImage: "slider.horizontal.3")
                        }
                        .accessibilityIdentifier("pokedex.presentation.open")
                    } label: {
                        Label(ExpansionPresentationText.title(presentation.layout), systemImage: "slider.horizontal.3")
                            .font(.subheadline)
                    }
                }
                printingsSection
            }
            .padding(
                .horizontal,
                presentation.layout == .grid ? PTLCardGridLayout.screenInset : PTLSpacing.md
            )
            .padding(.top, PTLSpacing.md)
            .padding(.bottom, PTLSpacing.lg)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background(appTheme.palette.background)
        .navigationTitle(displayName)
        .navigationBarTitleDisplayMode(.inline)
        .task { await enrichmentViewModel.load(repository: enrichmentRepository) }
        .sheet(isPresented: $isPresentationSheetPresented) {
            CardBrowserPresentationSheet(
                presentation: $presentation,
                sampleSlots: Array(resolvedSpecies.printings.prefix(25)),
                ownedSlotIDs: Set(resolvedSpecies.printings.filter(\.isOwned).map(\.id)),
                isExpansion: false
            )
        }
        .onChange(of: presentation) { _, value in
            presentationStore.save(value, scope: "pokedexLinkedCards")
            presentationStore.savePage(value.binder.rememberPage ? binderPage : 0, scope: binderScope)
        }
        .onChange(of: binderPage) { _, value in
            if presentation.binder.rememberPage { presentationStore.savePage(value, scope: binderScope) }
        }
    }

    /// Printings of the resolved species. A summary-only species
    /// (opened from the launch snapshot before the refresh landed)
    /// shimmers while the refresh is pending and says honestly that
    /// the printings are not loaded if it failed — never an empty
    /// grid pretending the species has no cards, since the header
    /// counts from the snapshot say otherwise.
    @ViewBuilder
    private var printingsSection: some View {
        if resolvedSpecies.isSummaryOnly {
            if printingsRefreshPending {
                LazyVGrid(
                    columns: presentation.layout == .grid
                        ? PTLCollectionLayout.gridColumns
                        : [GridItem(.flexible())],
                    spacing: presentation.layout == .grid ? PTLCardGridLayout.rowSpacing : PTLSpacing.sm
                ) {
                    ForEach(0 ..< 6, id: \.self) { _ in
                        PTLSkeletonCard()
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.Pokedex.loading)
            } else {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    Text(L10n.Pokedex.speciesUnavailableTitle)
                        .font(PTLTypography.headline)
                        .foregroundStyle(appTheme.palette.textPrimary)
                    Text(L10n.Pokedex.speciesUnavailableDescription)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    if let catalogViewModel, !catalogViewModel.hasLoadedFreshCatalog {
                        Button(L10n.Pokedex.enrichmentRetry) {
                            Task { await catalogViewModel.load() }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            CardBrowserContent(
                slots: resolvedSpecies.printings,
                ownership: printingOwnership,
                presentation: presentation,
                page: $binderPage,
                identifierPrefix: "pokedex.printing", destination: { cardDetail($0) }
            )
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: PTLSpacing.md) {
            PokedexArtworkView(
                artwork: enrichment?.artwork ?? resolvedSpecies.artwork,
                presentation: .detailed,
                fallbackCard: resolvedSpecies.representativeCard,
                accessibilityLabel: L10n.Pokedex.artworkAccessibility(name: displayName)
            )
            .frame(width: 132, height: 132)
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                HStack(spacing: PTLSpacing.xs) {
                    Text(verbatim: L10n.Pokedex.dexNumberLabel(resolvedSpecies.dexID))
                        .font(PTLTypography.badge)
                        .foregroundStyle(appTheme.palette.accentText)
                        .padding(.horizontal, PTLSpacing.xs)
                        .padding(.vertical, PTLSpacing.xxs)
                        .background(appTheme.palette.surface.opacity(0.72), in: Capsule())
                    if let roman = generationRoman {
                        Text(L10n.Pokedex.generation(roman))
                            .font(PTLTypography.badge)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
                Text(displayName)
                    .font(PTLTypography.title2)
                    .foregroundStyle(appTheme.palette.textPrimary)
                if let genus = enrichment?.genus(languageCode: languageCode) {
                    Text(genus.text)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                if let types = enrichment?.types, !types.isEmpty {
                    HStack(spacing: PTLSpacing.xs) {
                        ForEach(types, id: \.self) { PokedexTypeChip(typeSlug: $0) }
                    }
                }
                if let enrichment, enrichment.heightMeters != nil || enrichment.weightKilograms != nil {
                    HStack(spacing: PTLSpacing.lg) {
                        if let meters = enrichment.heightMeters {
                            heroMetric(
                                title: L10n.Pokedex.heightTitle,
                                value: L10n.Pokedex.heightValue(meters: meters)
                            )
                        }
                        if let kilograms = enrichment.weightKilograms {
                            heroMetric(
                                title: L10n.Pokedex.weightTitle,
                                value: L10n.Pokedex.weightValue(kilograms: kilograms)
                            )
                        }
                    }
                }
                Text(verbatim: "\(L10n.Pokedex.printingsCount(resolvedSpecies.printingsCount)) · \(ownedText)")
                    .font(.caption)
                    .foregroundStyle(
                        resolvedSpecies.ownedCopies > 0
                            ? appTheme.palette.successText
                            : appTheme.palette.textSecondary
                    )
            }
            Spacer(minLength: 0)
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PokedexTypeStyle.heroGradient(
                primaryType: enrichment?.primaryType,
                palette: appTheme.palette
            ),
            in: RoundedRectangle(cornerRadius: appTheme.cornerRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: appTheme.cornerRadius)
                .strokeBorder(appTheme.palette.border.opacity(0.55), lineWidth: 1)
        }
    }

    private var displayName: String {
        let speciesLanguage = userProfileRepository?.load().cardLanguage.identifier ?? languageCode
        return PokedexSpeciesNames.name(dexID: resolvedSpecies.dexID, languageCode: speciesLanguage)
            ?? enrichment?.localizedName(languageCode: languageCode)?.text
            ?? resolvedSpecies.displayName
    }

    private var generationRoman: String? {
        enrichment?.generationRomanNumeral
            ?? resolvedSpecies.generation.flatMap(PokedexGeneration.romanNumeral)
    }

    private func heroMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            Text(value)
                .font(PTLTypography.headline)
                .foregroundStyle(appTheme.palette.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    private var ownedText: String {
        L10n.Pokedex.ownedSummary(
            ownedPrintings: resolvedSpecies.ownedPrintingsCount,
            totalPrintings: resolvedSpecies.printingsCount,
            copies: resolvedSpecies.ownedCopies
        )
    }

    private var binderScope: String { "pokedexLinkedCards.\(species.dexID)" }

    private var printingOwnership: [String: CardCollectionSlotOwnershipSummary] {
        Dictionary(uniqueKeysWithValues: resolvedSpecies.printings.map { printing in
            (printing.id, CardCollectionSlotOwnershipSummary(
                slotID: printing.id, ownedVariantsCount: printing.isOwned ? 1 : 0,
                totalVariantsCount: printing.variants.count, totalOwnedCopiesCount: printing.ownedCopies
            ))
        })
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
        Group {
            if let species = viewModel.species(dexID: dexID) {
                PokedexSpeciesDetailView(
                    species: species,
                    catalogSpecies: viewModel.catalog?.species ?? [],
                    catalogViewModel: viewModel,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    logger: logger
                )
            } else if viewModel.errorMessage == nil,
                      viewModel.catalog == nil || viewModel.isLoading {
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
