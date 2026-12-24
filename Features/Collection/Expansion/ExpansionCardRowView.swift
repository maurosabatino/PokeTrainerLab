import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Read-only content of the list cell. Quantity buttons are siblings of
/// the Navigation action so editing cannot accidentally open card detail.
struct CardBrowserRow<Slot: CardBrowserItem>: View {
    @Environment(\.appTheme) private var appTheme
    let slot: Slot
    let ownershipSummary: CardCollectionSlotOwnershipSummary?
    let relevance: CompetitiveRelevance?
    let options: ExpansionListOptions
    let isSelectionModeEnabled: Bool
    let isSelected: Bool
    let showsInlineEditor: Bool
    var graysMissingArtwork = false
    var cachedPrice: Double?

    var body: some View {
        HStack(spacing: PTLSpacing.sm) {
            if isSelectionModeEnabled {
                PTLSelectionCheckmark(isSelected: isSelected)
            }
            thumbnail
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                if options.showName {
                    Text(slot.browserCard.name)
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
                if options.showName, slot.browserShowsIllustrator, let illustrator = slot.browserCard.illustrator {
                    Text(illustrator)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .lineLimit(1)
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
    }

    private var thumbnail: some View {
        CardThumbnailImageView(card: slot.browserCard, bucket: .rowThumbnail)
            .saturation(ExpansionPresentation.desaturatesArtwork(
                enabled: graysMissingArtwork, isOwned: ownershipSummary?.isOwned
            ) ? 0 : 1)
            .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
            .frame(width: options.isCompact ? 35 : 47)
            .ptlCardArtworkShadow(elevated: false)
            .accessibilityHidden(true)
    }

    private var metadataText: String {
        let card = slot.browserCard
        var parts: [String] = []
        if options.showSetCode { parts.append(card.setAbbreviation.isEmpty ? card.setCode.uppercased() : card.setAbbreviation) }
        if options.showNumber { parts.append(card.collectorNumber.full) }
        if slot.browserShowsCopyCount, options.showQuantity, slot.browserHasMultipleVariants {
            parts.append(L10n.MyCollection.variantsBadge(slot.browserVariantCount))
        }
        // Unambiguous finish only; a grouped row can contain several finishes.
        if options.showFinish, !slot.browserHasMultipleVariants, let finish = CardPrintingPresentation.finishLabel(for: card) {
            parts.append(finish)
        }
        return parts.joined(separator: " · ")
    }

    private var accessibilityLabel: String {
        let card = slot.browserCard
        let ownership = ownershipSummary?.isOwned == true
            ? L10n.Common.Accessibility.ownedCopies(name: card.name, count: ownershipSummary?.totalOwnedCopiesCount ?? 0)
            : L10n.Common.Accessibility.notOwned(name: card.name)
        var parts = [ownership, card.setAbbreviation, card.collectorNumber.full]
        if let relevance {
            parts.append(L10n.Collection.Expansion.inDecksAccessibility(
                copies: relevance.requiredCopies, decks: relevance.deckNames.joined(separator: ", ")
            ))
        }
        if options.showFinish, !slot.browserHasMultipleVariants, let finish = CardPrintingPresentation.finishLabel(for: card) {
            parts.append(finish)
        }
        if options.showPrice, let cachedPrice {
            parts.append(cachedPrice.formatted(.currency(code: "EUR")))
        }
        return parts.joined(separator: ", ")
    }

}
