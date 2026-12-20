import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Mosaic cell for a deck, artwork-first (`PTLCardGridLayout`):
/// main-card artwork when the catalog provides one (otherwise the
/// deck icon tile) filling the cell, name and build state in the
/// discreet bottom overlay. The deck model carries no format or
/// match record, so state is the card total against 60 plus the
/// section split, combined on one overlay line.
struct DeckGridCellView: View {
    @Environment(\.appTheme) private var appTheme

    let deck: Deck
    let artworkCard: CardSummary?

    var body: some View {
        artwork
            .overlay(alignment: .bottom) {
                PTLCardGridInfoOverlay {
                    VStack(alignment: .leading, spacing: PTLCardGridLayout.infoSpacing) {
                        Text(deck.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textPrimary)
                            .lineLimit(PTLCardGridLayout.nameLineLimit, reservesSpace: true)
                        stateLine
                    }
                }
            }
            .ptlCardArtworkShadow()
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private var artwork: some View {
        if let artworkCard {
            CardThumbnailImageView(card: artworkCard)
                .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        } else {
            RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                .fill(appTheme.palette.accentSoft)
                .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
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
        HStack(spacing: PTLSpacing.xxs) {
            Text(verbatim: "\(deck.totalCardsCount)/60")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(
                    deck.totalCardsCount == 60
                        ? appTheme.palette.successText
                        : appTheme.palette.warning
                )
            Text(verbatim: "P: \(deck.pokemonCount) · T: \(deck.trainerCount) · E: \(deck.energyCount)")
                .font(.caption2)
                .foregroundStyle(appTheme.palette.textSecondary)
                .lineLimit(PTLCardGridLayout.metadataLineLimit)
                .minimumScaleFactor(0.8)
            if !deck.unresolvedImportLines.isEmpty {
                Label(
                    "\(deck.unresolvedImportLines.count)",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption2)
                .foregroundStyle(appTheme.palette.warning)
                .accessibilityLabel(
                    L10n.Decks.Detail.unresolved(deck.unresolvedImportLines.count)
                )
            }
        }
        .lineLimit(PTLCardGridLayout.metadataLineLimit, reservesSpace: true)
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
