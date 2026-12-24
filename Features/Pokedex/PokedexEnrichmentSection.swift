import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// PokéAPI enrichment block inside the species detail: Pokédex
/// description, base stats, evolution chain with artwork and
/// forms/varieties (name/genus/types/height/weight live in the hero).
/// Loaded on demand for this species only by the detail view, which
/// owns the view model so the hero can use the same enrichment; when
/// unavailable (offline, nothing cached) the section says so and the
/// TCGDex printings below remain the source of truth.
struct PokedexEnrichmentSection: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.pokedexEnrichmentRepository) private var enrichmentRepository

    /// Owned by `PokedexSpeciesDetailView` (shared with the hero).
    let viewModel: PokedexEnrichmentViewModel

    private let species: PokedexSpecies
    /// Species present in the local catalog, so evolution stages can
    /// link to their detail (and say honestly when one is absent).
    /// Nil = catalog unknown at this entry point: stages stay unlinked
    /// and unlabelled rather than claiming absence.
    private let catalogSpecies: [PokedexSpecies]?
    /// Threaded to evolution-chip destinations so a summary-only
    /// species opened from a chip also picks up its printings when
    /// the catalog refresh lands.
    private let catalogViewModel: PokedexViewModel?
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        viewModel: PokedexEnrichmentViewModel,
        species: PokedexSpecies,
        catalogSpecies: [PokedexSpecies]?,
        catalogViewModel: PokedexViewModel? = nil,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        logger: AppLogger? = nil
    ) {
        self.viewModel = viewModel
        self.species = species
        self.catalogSpecies = catalogSpecies
        self.catalogViewModel = catalogViewModel
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.logger = logger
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
    }

    @ViewBuilder
    private var content: some View {
        if let enrichment = viewModel.enrichment {
            VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                summaryCard(enrichment)
                if !enrichment.baseStats.isEmpty {
                    statsCard(enrichment)
                }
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

    // MARK: - Base stats

    private func statsCard(_ enrichment: PokedexSpeciesEnrichment) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.Pokedex.statsTitle)
                .font(PTLTypography.headline)
                .foregroundStyle(appTheme.palette.accent)
            PTLCardContainer {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    ForEach(enrichment.baseStats) { stat in
                        statRow(stat, primaryType: enrichment.primaryType)
                    }
                    Divider()
                    HStack {
                        Text(L10n.Pokedex.statsTotal)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textPrimary)
                        Spacer()
                        Text(enrichment.baseStatTotal, format: .number)
                            .font(PTLTypography.headline)
                            .foregroundStyle(appTheme.palette.textPrimary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func statRow(_ stat: PokedexBaseStat, primaryType: String?) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            Text(L10n.Pokedex.statName(slug: stat.slug))
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.textSecondary)
                .frame(width: 110, alignment: .leading)
            Text(stat.value, format: .number)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .frame(width: 36, alignment: .trailing)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(appTheme.palette.surfaceMuted)
                    Capsule()
                        .fill(PokedexTypeStyle.color(for: primaryType, palette: appTheme.palette))
                        .frame(width: geometry.size.width * stat.fraction)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    private func typeChips(_ types: [String]) -> some View {
        HStack(spacing: PTLSpacing.xs) {
            ForEach(types, id: \.self) { PokedexTypeChip(typeSlug: $0) }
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
                    catalogViewModel: catalogViewModel,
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
            PokedexArtworkView(
                artwork: node.artwork,
                presentation: .lightweight,
                fallbackCard: catalogEntry?.representativeCard
            )
            .frame(width: 48, height: 48)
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

    /// Height/weight/stat-total line for a fetched form; nil when the
    /// variety was beyond the fetch cap (nothing invented).
    private func varietyDetail(_ variety: PokedexVariety) -> String? {
        var parts: [String] = []
        if let meters = variety.heightMeters {
            parts.append(L10n.Pokedex.heightValue(meters: meters))
        }
        if let kilograms = variety.weightKilograms {
            parts.append(L10n.Pokedex.weightValue(kilograms: kilograms))
        }
        if !variety.baseStats.isEmpty {
            parts.append("\(L10n.Pokedex.statsTotal) \(variety.baseStatTotal)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func varietiesCard(_ enrichment: PokedexSpeciesEnrichment) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.Pokedex.varietiesTitle)
                .font(PTLTypography.headline)
                .foregroundStyle(appTheme.palette.accent)
            PTLCardContainer {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    ForEach(enrichment.varieties) { variety in
                        HStack(spacing: PTLSpacing.sm) {
                            PokedexArtworkView(artwork: variety.displayArtwork, presentation: .detailed)
                                .frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(variety.displayLabel(speciesSlug: enrichment.slug)
                                    ?? L10n.Pokedex.baseForm)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(appTheme.palette.textPrimary)
                                if let detail = varietyDetail(variety) {
                                    Text(verbatim: detail)
                                        .font(.caption)
                                        .foregroundStyle(appTheme.palette.textSecondary)
                                }
                            }
                            Spacer()
                            if !variety.types.isEmpty {
                                typeChips(variety.types)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        if variety.id != enrichment.varieties.last?.id {
                            Divider()
                        }
                    }
                }
            }
        }
    }
}
