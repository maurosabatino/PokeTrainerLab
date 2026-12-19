import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// PokéAPI enrichment block inside the species detail: localized name,
/// genus, generation, types, Pokédex description, forms/varieties and
/// the evolution chain. Loaded on demand for this species only; when
/// unavailable (offline, nothing cached) the section says so and the
/// TCGDex printings below remain the source of truth. No official
/// artwork: evolution chips reuse the catalog card thumbnails.
struct PokedexEnrichmentSection: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.pokedexEnrichmentRepository) private var enrichmentRepository
    @State private var viewModel: PokedexEnrichmentViewModel

    private let species: PokedexSpecies
    /// Species present in the local catalog, so evolution stages can
    /// link to their detail (and say honestly when one is absent).
    /// Nil = catalog unknown at this entry point: stages stay unlinked
    /// and unlabelled rather than claiming absence.
    private let catalogSpecies: [PokedexSpecies]?
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        species: PokedexSpecies,
        catalogSpecies: [PokedexSpecies]?,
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
        _viewModel = State(
            initialValue: PokedexEnrichmentViewModel(dexID: species.dexID, logger: logger)
        )
    }

    private var languageCode: String {
        Bundle.main.preferredLocalizations.first ?? "en"
    }

    var body: some View {
        Group {
            if enrichmentRepository != nil {
                content
            }
        }
        .task { await viewModel.load(repository: enrichmentRepository) }
    }

    @ViewBuilder
    private var content: some View {
        if let enrichment = viewModel.enrichment {
            VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                summaryCard(enrichment)
                if let chain = enrichment.evolutionChain, chain.stages.count > 1 {
                    evolutionCard(chain)
                }
                if enrichment.varieties.count > 1 {
                    varietiesCard(enrichment)
                }
            }
        } else if viewModel.isLoading {
            PTLCardContainer {
                HStack(spacing: PTLSpacing.sm) {
                    ProgressView()
                    Text(L10n.Pokedex.enrichmentLoading)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
        } else if viewModel.loadFailed {
            PTLCardContainer {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    Text(L10n.Pokedex.enrichmentUnavailableTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appTheme.palette.textPrimary)
                    Text(L10n.Pokedex.enrichmentUnavailableDescription)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    Button(L10n.Pokedex.enrichmentRetry) {
                        Task { await viewModel.retry(repository: enrichmentRepository) }
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
        }
    }

    // MARK: - Summary

    private func summaryCard(_ enrichment: PokedexSpeciesEnrichment) -> some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.sm) {
                    if let name = enrichment.localizedName(languageCode: languageCode) {
                        Text(name.text)
                            .font(.headline)
                            .foregroundStyle(appTheme.palette.textPrimary)
                    }
                    if let genus = enrichment.genus(languageCode: languageCode) {
                        Text(genus.text)
                            .font(.subheadline)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    Spacer()
                    if let roman = enrichment.generationRomanNumeral {
                        Text(L10n.Pokedex.generation(roman))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(appTheme.palette.accentText)
                            .padding(.horizontal, PTLSpacing.xs)
                            .padding(.vertical, PTLSpacing.xxs)
                            .background(appTheme.palette.accentSoft, in: Capsule())
                    }
                }
                if !enrichment.types.isEmpty {
                    typeChips(enrichment.types)
                }
                if let flavor = enrichment.flavorText(languageCode: languageCode) {
                    Text(flavor.text)
                        .font(.body)
                        .foregroundStyle(appTheme.palette.textPrimary)
                    if flavor.isFallback {
                        Text(L10n.Pokedex.descriptionFallbackNote)
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
                Text(L10n.Pokedex.enrichmentSource)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }

    private func typeChips(_ types: [String]) -> some View {
        HStack(spacing: PTLSpacing.xs) {
            ForEach(types, id: \.self) { type in
                Text(L10n.Pokedex.typeName(slug: type))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(appTheme.palette.accentText)
                    .padding(.horizontal, PTLSpacing.sm)
                    .padding(.vertical, PTLSpacing.xxs)
                    .background(appTheme.palette.accentSoft, in: Capsule())
            }
        }
    }

    // MARK: - Evolution chain

    private func evolutionCard(_ chain: PokedexEvolutionNode) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.Pokedex.evolutionTitle)
                .font(PTLTypography.headline)
                .foregroundStyle(appTheme.palette.accent)
            PTLCardContainer {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    ForEach(Array(chain.stages.enumerated()), id: \.offset) { index, stage in
                        if index > 0 {
                            Image(systemName: "arrow.down")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(appTheme.palette.textSecondary)
                                .accessibilityHidden(true)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: PTLSpacing.sm) {
                                ForEach(stage) { node in
                                    evolutionChip(node)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func evolutionChip(_ node: PokedexEvolutionNode) -> some View {
        let catalogEntry = catalogSpecies?.first { $0.dexID == node.dexID }
        if node.dexID == species.dexID {
            evolutionChipLabel(node, catalogEntry: catalogEntry, isCurrent: true)
        } else if let catalogEntry {
            NavigationLink {
                PokedexSpeciesDetailView(
                    species: catalogEntry,
                    catalogSpecies: catalogSpecies,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    logger: logger
                )
            } label: {
                evolutionChipLabel(node, catalogEntry: catalogEntry, isCurrent: false)
            }
            .buttonStyle(.plain)
        } else if catalogSpecies != nil {
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                evolutionChipLabel(node, catalogEntry: nil, isCurrent: false)
                Text(L10n.Pokedex.evolutionNotInCatalog)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        } else {
            evolutionChipLabel(node, catalogEntry: nil, isCurrent: false)
        }
    }

    private func evolutionChipLabel(
        _ node: PokedexEvolutionNode,
        catalogEntry: PokedexSpecies?,
        isCurrent: Bool
    ) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            if let card = catalogEntry?.representativeCard {
                CardThumbnailImageView(card: card)
                    .frame(width: 30, height: 42)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: L10n.Pokedex.dexNumberLabel(node.dexID))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(appTheme.palette.textSecondary)
                Text(catalogEntry?.displayName ?? node.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
            }
        }
        .padding(.horizontal, PTLSpacing.sm)
        .padding(.vertical, PTLSpacing.xs)
        .background(
            isCurrent ? appTheme.palette.accentSoft : appTheme.palette.surfaceMuted,
            in: RoundedRectangle(cornerRadius: appTheme.gridCardRadius)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - Varieties

    private func varietiesCard(_ enrichment: PokedexSpeciesEnrichment) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.Pokedex.varietiesTitle)
                .font(PTLTypography.headline)
                .foregroundStyle(appTheme.palette.accent)
            PTLCardContainer {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    ForEach(enrichment.varieties) { variety in
                        HStack(spacing: PTLSpacing.sm) {
                            Text(variety.displayLabel(speciesSlug: enrichment.slug)
                                ?? L10n.Pokedex.baseForm)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(appTheme.palette.textPrimary)
                            Spacer()
                            if !variety.types.isEmpty {
                                typeChips(variety.types)
                            }
                        }
                        if variety.id != enrichment.varieties.last?.id {
                            Divider()
                        }
                    }
                }
            }
        }
    }
}
