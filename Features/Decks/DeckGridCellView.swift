import Foundation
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

/// A deck's build counts are shared by the resume card and the editor.
struct DeckCompositionStrip: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let deck: Deck

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PTLSpacing.sm))
            : AnyLayout(HStackLayout(alignment: .top, spacing: PTLSpacing.sm))
        layout {
            metric(L10n.Decks.Detail.pokemon, count: deck.pokemonCount, icon: "circle.hexagongrid")
            metric(L10n.Decks.Detail.trainer, count: deck.trainerCount, icon: "person.crop.rectangle")
            metric(L10n.Decks.Detail.energy, count: deck.energyCount, icon: "bolt")
        }
        .padding(.vertical, PTLSpacing.sm)
    }

    private func metric(_ label: String, count: Int, icon: String) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            HStack(spacing: PTLSpacing.xxs) {
                Image(systemName: icon)
                    .accessibilityHidden(true)
                Text(label)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(PTLTypography.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
            Text(count, format: .number)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(appTheme.palette.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Text(count, format: .number))
    }
}

struct DeckMatchHero: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let deck: Deck
    let artworkURL: URL?
    var eyebrow: String?

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PTLSpacing.md))
            : AnyLayout(HStackLayout(spacing: PTLSpacing.md))
        layout {
            heading.frame(maxWidth: .infinity, alignment: .leading)
            poster.frame(width: 100, height: 138)
        }
        .padding(PTLSpacing.screen)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: appTheme.cornerRadius)
                .fill(
                    LinearGradient(
                        colors: [appTheme.palette.hero, appTheme.palette.heroEnd],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .accessibilityHidden(true)
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            if let eyebrow {
                Text(eyebrow)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(appTheme.palette.heroSecondary)
            }
            Text(deck.name)
                .font(.title2.weight(.semibold))
                .foregroundStyle(appTheme.palette.heroText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Label {
                Text(verbatim: "\(deck.totalCardsCount) / 60")
                    .font(.subheadline.monospacedDigit())
            } icon: {
                Image(systemName: "rectangle.stack")
            }
            .foregroundStyle(appTheme.palette.heroSecondary)
            .accessibilityLabel(L10n.Decks.Detail.totalCards)
            .accessibilityValue("\(deck.totalCardsCount) / 60")
        }
    }

    @ViewBuilder
    private var poster: some View {
        if let artworkURL {
            CachedAsyncImage(url: artworkURL, bucket: .thumbnail) { phase in
                switch phase {
                case let .success(image):
                    image.resizable().scaledToFit()
                default:
                    placeholder
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.tile))
            .accessibilityHidden(true)
        } else {
            placeholder.accessibilityHidden(true)
        }
    }

    private var placeholder: some View {
        Image(systemName: "rectangle.stack")
            .font(.title2)
            .foregroundStyle(appTheme.palette.heroSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(appTheme.palette.heroText.opacity(0.08), in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile))
    }
}
