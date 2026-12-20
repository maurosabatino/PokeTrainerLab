import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Mosaic cell for a deck: main-card artwork when the catalog provides
/// one (otherwise the deck icon tile), name and build state. The deck
/// model carries no format or match record, so state is the card total
/// against 60 plus the section split.
struct DeckGridCellView: View {
    @Environment(\.appTheme) private var appTheme

    let deck: Deck
    let artworkCard: CardSummary?

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            artwork
                .ptlCardArtworkShadow()
            Text(deck.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .lineLimit(2, reservesSpace: true)
            stateLine
            Text(verbatim: "P: \(deck.pokemonCount) · T: \(deck.trainerCount) · E: \(deck.energyCount)")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                .lineLimit(1, reservesSpace: true)
        }
        .padding(PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.gridCardRadius, shadow: .gridCell)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private var artwork: some View {
        if let artworkCard {
            CardThumbnailImageView(card: artworkCard)
                .aspectRatio(0.716, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        } else {
            RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                .fill(appTheme.palette.accentSoft)
                .aspectRatio(0.716, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .overlay {
                    Image(systemName: "square.stack.3d.up")
                        .font(.largeTitle)
                        .foregroundStyle(appTheme.palette.accentText)
                }
                .accessibilityHidden(true)
        }
    }

    private var stateLine: some View {
        HStack(spacing: PTLSpacing.xs) {
            Text(verbatim: "\(deck.totalCardsCount)/60")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(
                    deck.totalCardsCount == 60
                        ? appTheme.palette.successText
                        : PTLColors.warning
                )
            if !deck.unresolvedImportLines.isEmpty {
                Label(
                    L10n.Decks.Detail.unresolved(deck.unresolvedImportLines.count),
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption2)
                .foregroundStyle(PTLColors.warning)
                .lineLimit(1)
            }
        }
    }

    private var accessibilityLabel: String {
        var parts = [
            deck.name,
            "\(L10n.Decks.Detail.totalCards): \(deck.totalCardsCount)/60",
            "P: \(deck.pokemonCount), T: \(deck.trainerCount), E: \(deck.energyCount)"
        ]
        if !deck.unresolvedImportLines.isEmpty {
            parts.append(L10n.Decks.Detail.unresolved(deck.unresolvedImportLines.count))
        }
        return parts.joined(separator: ", ")
    }
}
