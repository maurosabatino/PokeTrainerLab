import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Read-only content of the list cell. Quantity buttons are siblings of
/// the Navigation action so editing cannot accidentally open card detail.
struct ExpansionCardRowView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.cardPricingProvider) private var pricingProvider
    @Environment(\.marketplacePreferencesStore) private var preferencesStore
    let slot: CardCollectionSlot
    let ownershipSummary: CardCollectionSlotOwnershipSummary?
    let relevance: CompetitiveRelevance?
    let options: ExpansionListOptions
    let isSelectionModeEnabled: Bool
    let isSelected: Bool
    let showsInlineEditor: Bool
    var graysMissingArtwork = false
    @State private var cachedPrice: Double?

    var body: some View {
        HStack(spacing: PTLSpacing.sm) {
            if isSelectionModeEnabled {
                PTLSelectionCheckmark(isSelected: isSelected)
            }
            thumbnail
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                if options.showName {
                    Text(slot.representativeCard.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appTheme.palette.textPrimary)
                        .lineLimit(options.isCompact ? 1 : 2)
                }
                if !metadataText.isEmpty {
                    Text(metadataText)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .lineLimit(options.isCompact ? 1 : 2)
                }
                if options.showPrice {
                    Text(cachedPrice?.formatted(.currency(code: "EUR")) ?? "—")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .accessibilityLabel(ExpansionPresentationText.cachedPrice)
                        .accessibilityValue(cachedPrice?.formatted(.currency(code: "EUR")) ?? ExpansionPresentationText.noPrice)
                }
            }

            Spacer(minLength: PTLSpacing.xxs)
            if options.showQuantity, !showsInlineEditor, let ownershipSummary {
                Text(ownershipSummary.totalOwnedCopiesCount, format: .number)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if !isSelectionModeEnabled && !showsInlineEditor {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, options.isCompact ? PTLSpacing.xxs : PTLSpacing.xs)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .task(id: priceRequest) { await loadCachedPrice() }
    }

    private var thumbnail: some View {
        CardThumbnailImageView(card: slot.representativeCard, bucket: .rowThumbnail)
            .saturation(ExpansionPresentation.desaturatesArtwork(
                enabled: graysMissingArtwork, isOwned: ownershipSummary?.isOwned
            ) ? 0 : 1)
            .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
            .frame(width: options.isCompact ? 35 : 47)
            .ptlCardArtworkShadow(elevated: false)
            .accessibilityHidden(true)
    }

    private var metadataText: String {
        let card = slot.representativeCard
        var parts: [String] = []
        if options.showSetCode, !card.setAbbreviation.isEmpty { parts.append(card.setAbbreviation) }
        if options.showNumber { parts.append(card.collectorNumber.full) }
        // Unambiguous finish only; a grouped row can contain several finishes.
        if options.showFinish, !slot.hasMultipleVariants, let finish = CardPrintingPresentation.finishLabel(for: card) {
            parts.append(finish)
        }
        return parts.joined(separator: " · ")
    }

    private var accessibilityLabel: String {
        let card = slot.representativeCard
        let ownership = ownershipSummary?.isOwned == true
            ? L10n.Common.Accessibility.ownedCopies(name: card.name, count: ownershipSummary?.totalOwnedCopiesCount ?? 0)
            : L10n.Common.Accessibility.notOwned(name: card.name)
        var parts = [ownership, card.collectorNumber.full]
        if let relevance {
            parts.append(L10n.Collection.Expansion.inDecksAccessibility(
                copies: relevance.requiredCopies, decks: relevance.deckNames.joined(separator: ", ")
            ))
        }
        if options.showFinish, !slot.hasMultipleVariants, let finish = CardPrintingPresentation.finishLabel(for: card) {
            parts.append(finish)
        }
        if options.showPrice, let cachedPrice {
            parts.append(cachedPrice.formatted(.currency(code: "EUR")))
        }
        return parts.joined(separator: ", ")
    }

    private var priceRequest: String? {
        let card = slot.representativeCard
        guard options.showPrice, !slot.hasMultipleVariants,
              card.sourceMetadata.provider == .tcgDex,
              !card.id.contains("__"),
              preferencesStore?.preferences.isEnabled(.cardmarket, for: card.language) ?? true else { return nil }
        return card.id
    }

    private func loadCachedPrice() async {
        cachedPrice = nil
        guard let request = priceRequest, let pricingProvider else { return }
        let card = slot.representativeCard
        let remoteID = "\(card.setCode)-\(card.collectorNumber.numerator)"
        // Cache only, no network while scrolling. Never use a price for
        // a different finish on grouped or non-primary rows.
        let pricing = try? await pricingProvider.cachedPricing(cardID: remoteID, language: card.language)
        guard !Task.isCancelled, priceRequest == request else { return }
        if let pricing {
            let entries = pricing.entries.filter { $0.variant?.isEmpty != false }
            cachedPrice = EvaluatePriceWatchUseCase().cachedPriceEUR(pricing: CardPricing(
                variantID: pricing.variantID, language: pricing.language, sourceProvider: pricing.sourceProvider, entries: entries
            ))
        }
    }
}
