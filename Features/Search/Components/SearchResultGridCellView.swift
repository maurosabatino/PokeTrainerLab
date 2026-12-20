import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Mosaic cell for card search results: artwork, name, set reference
/// and owned copies when the collection holds the printing.
struct SearchResultGridCellView: View {
    @Environment(\.appTheme) private var appTheme

    let card: PokemonCard
    let ownedCopies: Int

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            artwork
            Text(card.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .lineLimit(2, reservesSpace: true)
            Text(verbatim: "\(card.setAbbreviation) · \(card.collectorNumber.full)")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                .lineLimit(1, reservesSpace: true)
                .minimumScaleFactor(0.8)
        }
        .padding(PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.gridCardRadius, shadow: .gridCell)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var artwork: some View {
        CardThumbnailImageView(card: card)
            .aspectRatio(0.716, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .ptlCardArtworkShadow(elevated: ownedCopies > 0)
            .overlay(alignment: .bottomTrailing) {
                if ownedCopies > 0 {
                    PTLOwnershipBadge(copiesCount: ownedCopies)
                        .padding(PTLSpacing.xxs)
                }
            }
            .accessibilityHidden(true)
    }

    private var accessibilityLabel: String {
        let ownership = ownedCopies > 0
            ? L10n.Common.Accessibility.ownedCopies(name: card.name, count: ownedCopies)
            : L10n.Common.Accessibility.notOwned(name: card.name)
        return "\(ownership), \(card.setAbbreviation) \(card.collectorNumber.full)"
    }
}
