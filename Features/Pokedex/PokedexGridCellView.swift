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

    private var badges: some View {
        HStack(spacing: PTLSpacing.xs) {
            PTLBadge(L10n.Pokedex.printingsCount(species.printings.count))
            if species.ownedCopies > 0 {
                PTLOwnershipBadge(copiesCount: species.ownedCopies)
            }
        }
        .lineLimit(1)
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
