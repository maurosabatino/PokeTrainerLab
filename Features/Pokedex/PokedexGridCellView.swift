import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Airy species tile: the sprite provides recognition, the text preserves
/// the dex number, printings and ownership without stacking background badges.
struct PokedexGridCellView: View {
    @Environment(\.appTheme) private var appTheme

    static let artworkHeight: CGFloat = 100

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
                .font(PTLTypography.subheadlineSemibold)
                .foregroundStyle(appTheme.palette.textPrimary)
                .modifier(PokedexTileTextRows(count: PTLCardGridLayout.nameLineLimit, unbounded: dynamicTypeSize.isAccessibilitySize))
            metadata
        }
        .padding(PTLSpacing.sm)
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
            presentation: .detailed,
            fallbackCard: species.representativeCard,
            displayBucket: .rowThumbnail
        )
        .frame(maxWidth: .infinity)
        .frame(height: Self.artworkHeight)
        .accessibilityHidden(true)
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(L10n.Pokedex.printingsCount(species.printingsCount))
                .font(PTLTypography.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                .modifier(PokedexTileTextRows(count: 2, unbounded: dynamicTypeSize.isAccessibilitySize))
            HStack(spacing: PTLSpacing.xxs) {
                Image(systemName: "checkmark.circle")
                Text(species.ownedCopies, format: .number)
                    .monospacedDigit()
            }
            .font(PTLTypography.caption)
            .foregroundStyle(appTheme.palette.successText)
            .opacity(species.ownedCopies > 0 ? 1 : 0)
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

private struct PokedexTileTextRows: ViewModifier {
    let count: Int
    let unbounded: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if unbounded {
            content.fixedSize(horizontal: false, vertical: true)
        } else {
            content.lineLimit(count, reservesSpace: true)
        }
    }
}
