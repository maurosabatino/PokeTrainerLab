import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// List row for a card slot in `ExpansionView` `.list` layout: small
/// thumbnail, name, collector number and owned/variant counts. The
/// mosaic keeps `CollectionSlotThumbnailView`; both are driven by the
/// same slot and ownership summary, so selection and navigation are
/// identical across layouts.
struct ExpansionCardRowView: View {
    @Environment(\.appTheme) private var appTheme
    let slot: CardCollectionSlot
    let ownershipSummary: CardCollectionSlotOwnershipSummary?
    let relevance: CompetitiveRelevance?
    let isSelectionModeEnabled: Bool
    let isSelected: Bool

    var body: some View {
        HStack(spacing: PTLSpacing.md) {
            if isSelectionModeEnabled {
                PTLSelectionCheckmark(isSelected: isSelected)
            }

            CardThumbnailImageView(card: slot.representativeCard, bucket: .rowThumbnail)
                .frame(width: 46)
                .aspectRatio(0.716, contentMode: .fit)
                .background(appTheme.palette.surfaceMuted)
                .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.md))
                .overlay {
                    RoundedRectangle(cornerRadius: PTLCornerRadius.md)
                        .strokeBorder(borderColor, lineWidth: isSelected ? 2 : 1)
                }

            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(slot.representativeCard.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
                    .lineLimit(1)

                Text(metadataText)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .lineLimit(1)

                if let relevance {
                    Label(
                        L10n.Collection.Expansion.inDecks(relevance.requiredCopies),
                        systemImage: "square.stack.3d.up.fill"
                    )
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(appTheme.palette.accent(for: appTheme), in: Capsule())
                    .foregroundStyle(appTheme.palette.onAccent)
                }
            }

            Spacer()

            if let ownershipSummary, ownershipSummary.isOwned {
                PTLOwnershipBadge(copiesCount: ownershipSummary.totalOwnedCopiesCount)
            }

            if !isSelectionModeEnabled {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        .padding(PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.cornerRadius, shadow: .gridCell)
        .overlay {
            RoundedRectangle(cornerRadius: appTheme.cornerRadius)
                .strokeBorder(
                    isSelected ? appTheme.palette.accent : Color.clear,
                    lineWidth: 2
                )
        }
        .contentShape(RoundedRectangle(cornerRadius: appTheme.cornerRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var borderColor: Color {
        if isSelected {
            return appTheme.palette.accent
        }

        if ownershipSummary?.isOwned == true {
            return appTheme.palette.success.opacity(0.55)
        }

        return appTheme.palette.border
    }

    private var metadataText: String {
        var parts = [slot.representativeCard.collectorNumber.full]
        if slot.hasMultipleVariants {
            parts.append("\(slot.variantsCount) varianti")
        }
        if let ownershipSummary, ownershipSummary.isOwned {
            parts.append("\(ownershipSummary.ownedVariantsCount)/\(ownershipSummary.totalVariantsCount)")
        }
        return parts.joined(separator: " · ")
    }

    private var accessibilityLabel: String {
        let name = slot.representativeCard.name
        let ownership: String
        if let ownershipSummary, ownershipSummary.isOwned {
            ownership = L10n.Common.Accessibility.ownedCopies(
                name: name, count: ownershipSummary.totalOwnedCopiesCount
            )
        } else {
            ownership = L10n.Common.Accessibility.notOwned(name: name)
        }
        var label = "\(ownership), \(metadataText)"
        if let relevance {
            label += ", " + L10n.Collection.Expansion.inDecksAccessibility(
                copies: relevance.requiredCopies,
                decks: relevance.deckNames.joined(separator: ", ")
            )
        }
        if isSelectionModeEnabled, isSelected {
            label += ", \(L10n.Common.Accessibility.selected)"
        }
        return label
    }
}
