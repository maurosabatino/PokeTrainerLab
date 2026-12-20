import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Mosaic cell for a Pokédex species: sprite, dex number and name,
/// printings badge and owned copies when present.
struct PokedexGridCellView: View {
    @Environment(\.appTheme) private var appTheme

    let species: PokedexSpecies

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            sprite
            Text(verbatim: L10n.Pokedex.dexNumberLabel(species.dexID))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(appTheme.palette.textSecondary)
                .lineLimit(1, reservesSpace: true)
            Text(species.displayName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .lineLimit(2, reservesSpace: true)
            badges
        }
        .padding(PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.gridCardRadius, shadow: .gridCell)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var sprite: some View {
        PokedexArtworkView(
            artwork: species.artwork,
            presentation: .lightweight,
            fallbackCard: species.representativeCard
        )
        .frame(maxWidth: .infinity)
        .frame(height: 72)
        .accessibilityHidden(true)
    }

    /// Stacked, never side by side: in a three-column mosaic the
    /// printings chip and the ownership badge squeezed each other
    /// into "25 st…". The chip now gets the full cell width and
    /// wraps legibly over two reserved lines, and the ownership
    /// row is always laid out (invisible when nothing is owned),
    /// so every cell has exactly the same height.
    private var badges: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            PTLBadge(
                L10n.Pokedex.printingsCount(species.printings.count),
                reservesTwoLines: true
            )
            PTLOwnershipBadge(copiesCount: max(1, species.ownedCopies))
                .opacity(species.ownedCopies > 0 ? 1 : 0)
                .accessibilityHidden(true)
        }
    }

    private var accessibilityLabel: String {
        let owned = L10n.Pokedex.ownedSummary(
            ownedPrintings: species.ownedPrintingsCount,
            totalPrintings: species.printings.count,
            copies: species.ownedCopies
        )
        let number = L10n.Pokedex.dexNumberLabel(species.dexID)
        let printings = L10n.Pokedex.printingsCount(species.printings.count)
        return "\(number) \(species.displayName), \(printings), \(owned)"
    }
}
