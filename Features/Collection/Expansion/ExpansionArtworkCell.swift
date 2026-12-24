import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

struct CardBrowserArtworkCell<Slot: CardBrowserItem>: View {
    @Environment(\.appTheme) private var theme
    let slot: Slot
    let ownership: CardCollectionSlotOwnershipSummary?
    let options: ExpansionGridOptions
    let isSelecting: Bool
    let isSelected: Bool
    let relevance: CompetitiveRelevance?
    var graysMissingArtwork = false
    var cachedPrice: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            artwork
            if options.showName {
                Text(slot.browserCard.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.palette.textPrimary)
                    .lineLimit(1, reservesSpace: true)
            }
            ExpansionGridMetadata(
                options: options, numberText: numberText, isOwned: ownership?.isOwned == true,
                priceText: cachedPrice?.formatted(.currency(code: "EUR")) ?? "—",
                ownedCopies: slot.browserShowsCopyCount ? ownership?.totalOwnedCopiesCount : nil,
                variants: slot.browserShowsCopyCount && slot.browserHasMultipleVariants ? slot.browserVariantCount : nil
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var artwork: some View {
        Color.clear
            .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
            .overlay {
                CardThumbnailImageView(card: slot.browserCard)
                    .saturation(ExpansionPresentation.desaturatesArtwork(
                        enabled: graysMissingArtwork, isOwned: ownership?.isOwned
                    ) ? 0 : 1)
            }
            .overlay(alignment: .topLeading) {
                if isSelecting {
                    PTLSelectionCheckmark(isSelected: isSelected)
                        .padding(PTLCardGridLayout.badgeInset)
                }
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius)
                        .strokeBorder(theme.palette.accent, lineWidth: 2)
                }
            }
            .ptlCardArtworkShadow(elevated: false)
    }

    private var numberText: String {
        let card = slot.browserCard
        let setCode = card.setAbbreviation.isEmpty ? card.setCode.uppercased() : card.setAbbreviation
        return [options.showSetCode ? setCode : nil, options.showNumber ? card.collectorNumber.full : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var accessibilityLabel: String {
        let card = slot.browserCard
        let ownedText = ownership?.isOwned == true
            ? L10n.Common.Accessibility.ownedCopies(name: card.name, count: ownership?.totalOwnedCopiesCount ?? 0)
            : L10n.Common.Accessibility.notOwned(name: card.name)
        var text = [ownedText, card.setAbbreviation, card.collectorNumber.full]
        if slot.browserHasMultipleVariants {
            text.append(L10n.MyCollection.variantsBadge(slot.browserVariantCount))
        }
        if options.priceVisible {
            text.append(ExpansionPresentationText.cachedPrice)
            text.append(cachedPrice?.formatted(.currency(code: "EUR")) ?? ExpansionPresentationText.noPrice)
        }
        if let relevance {
            text.append(L10n.Collection.Expansion.inDecksAccessibility(
                copies: relevance.requiredCopies, decks: relevance.deckNames.joined(separator: ", ")
            ))
        }
        return text.joined(separator: ", ")
    }
}

/// Shared by the real grid and its settings preview. A set code reserves
/// the first metadata line; otherwise price and collector number can share
/// it, falling back vertically for narrow columns and larger text sizes.
struct ExpansionGridMetadata: View {
    @Environment(\.appTheme) private var theme
    let options: ExpansionGridOptions
    let numberText: String
    let isOwned: Bool
    let priceText: String
    var ownedCopies: Int?
    var variants: Int?

    var body: some View {
        if options.priceVisible || options.showOwnership || !numberText.isEmpty {
            if options.priceVisible && !options.showSetCode {
                ViewThatFits(in: .horizontal) {
                    metadataRow(includePrice: true)
                    stackedMetadata
                }
            } else {
                stackedMetadata
            }
        }
    }

    private var stackedMetadata: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            if !numberText.isEmpty || options.showOwnership { metadataRow(includePrice: false) }
            if options.priceVisible { priceLabel }
        }
    }

    private func metadataRow(includePrice: Bool) -> some View {
        HStack(spacing: 3) {
            if !numberText.isEmpty {
                Text(numberText)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(theme.palette.textSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: includePrice, vertical: false)
            }
            if includePrice {
                if !numberText.isEmpty {
                    Text(verbatim: "·").font(.caption2).foregroundStyle(theme.palette.textSecondary)
                }
                priceLabel.fixedSize(horizontal: true, vertical: false)
            }
            if options.showOwnership {
                Spacer(minLength: 0)
                if let variants {
                    Text(L10n.MyCollection.variantsBadge(variants))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(theme.palette.textSecondary)
                }
                if let ownedCopies, isOwned {
                    Text(ownedCopies, format: .number)
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(theme.palette.successText)
                }
                Image(systemName: isOwned ? "checkmark.circle.fill" : "circle")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(isOwned ? theme.palette.successText : theme.palette.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 15)
    }

    private var priceLabel: some View {
        Text(priceText)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(theme.palette.textSecondary)
            .lineLimit(1)
    }
}
