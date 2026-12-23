import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

struct ExpansionArtworkCell: View {
    @Environment(\.appTheme) private var theme
    let slot: CardCollectionSlot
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
                Text(slot.representativeCard.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.palette.textPrimary)
                    .lineLimit(1, reservesSpace: true)
            }
            if options.showSetCode || options.showNumber || options.showOwnership {
                HStack(spacing: 3) {
                    if !numberText.isEmpty {
                        Text(numberText)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(theme.palette.textSecondary)
                            .lineLimit(1)
                    }
                    if options.showOwnership {
                        Spacer(minLength: 0)
                        Image(systemName: ownership?.isOwned == true ? "checkmark.circle.fill" : "circle")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(ownership?.isOwned == true ? theme.palette.successText : theme.palette.textSecondary)
                    }
                }
                .frame(minHeight: 15)
            }
            if options.priceVisible {
                Text(cachedPrice?.formatted(.currency(code: "EUR")) ?? "—")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(theme.palette.textSecondary)
                    .lineLimit(1, reservesSpace: true)
            }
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
                CardThumbnailImageView(card: slot.representativeCard)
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
        let card = slot.representativeCard
        return [options.showSetCode ? card.setAbbreviation : nil, options.showNumber ? card.collectorNumber.full : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var accessibilityLabel: String {
        let card = slot.representativeCard
        let ownedText = ownership?.isOwned == true
            ? L10n.Common.Accessibility.ownedCopies(name: card.name, count: ownership?.totalOwnedCopiesCount ?? 0)
            : L10n.Common.Accessibility.notOwned(name: card.name)
        var text = [ownedText, card.collectorNumber.full]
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
