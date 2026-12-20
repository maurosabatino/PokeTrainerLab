import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Mosaic cell for a Pokédex species: sprite, dex number and name,
/// printings badge and owned copies when present. The sprite is not
/// card artwork, so info stays under it — but on the shared grid
/// tokens: minimal cell padding, tight spacing, normalized heights,
/// and no shadow (the surface is flat; only card-artwork cells carry
/// the single artwork shadow).
struct PokedexGridCellView: View {
    @Environment(\.appTheme) private var appTheme

    let species: PokedexSpecies

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            sprite
            Text(verbatim: L10n.Pokedex.dexNumberLabel(species.dexID))
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(appTheme.palette.textSecondary)
                .lineLimit(PTLCardGridLayout.metadataLineLimit, reservesSpace: true)
            Text(species.displayName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .lineLimit(PTLCardGridLayout.nameLineLimit, reservesSpace: true)
            badges
        }
        .padding(PTLSpacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            appTheme.palette.surface,
            in: RoundedRectangle(cornerRadius: appTheme.gridCardRadius)
        )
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
        .frame(height: PTLCardGridLayout.speciesArtworkHeight)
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
                L10n.Pokedex.printingsCount(species.printingsCount),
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
            totalPrintings: species.printingsCount,
            copies: species.ownedCopies
        )
        let number = L10n.Pokedex.dexNumberLabel(species.dexID)
        let printings = L10n.Pokedex.printingsCount(species.printingsCount)
        return "\(number) \(species.displayName), \(printings), \(owned)"
    }
}
