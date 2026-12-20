import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Mosaic cell for card search results, artwork-first
/// (`PTLCardGridLayout`): the card image fills the cell, name and set
/// reference float in the discreet bottom overlay, owned copies ride
/// the top-trailing badge. No mat, no inner padding, one shadow.
struct SearchResultGridCellView: View {
    @Environment(\.appTheme) private var appTheme

    let card: PokemonCard
    let ownedCopies: Int

    var body: some View {
        artwork
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
    }

    private var artwork: some View {
        CardThumbnailImageView(card: card)
            .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topTrailing) {
                if ownedCopies > 0 {
                    PTLOwnershipBadge(copiesCount: ownedCopies)
                        .padding(PTLCardGridLayout.badgeInset)
                }
            }
            .overlay(alignment: .bottom) {
                PTLCardGridInfoOverlay {
                    VStack(alignment: .leading, spacing: PTLCardGridLayout.infoSpacing) {
                        Text(card.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textPrimary)
                            .lineLimit(PTLCardGridLayout.nameLineLimit, reservesSpace: true)
                        Text(verbatim: "\(card.setAbbreviation) · \(card.collectorNumber.full)")
                            .font(.caption2)
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .lineLimit(PTLCardGridLayout.metadataLineLimit, reservesSpace: true)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            .ptlCardArtworkShadow(elevated: ownedCopies > 0)
            .accessibilityHidden(true)
    }

    private var accessibilityLabel: String {
        let ownership = ownedCopies > 0
            ? L10n.Common.Accessibility.ownedCopies(name: card.name, count: ownedCopies)
            : L10n.Common.Accessibility.notOwned(name: card.name)
        return "\(ownership), \(card.setAbbreviation) \(card.collectorNumber.full)"
    }
}
