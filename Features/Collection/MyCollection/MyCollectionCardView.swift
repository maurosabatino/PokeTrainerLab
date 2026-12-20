import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// One owned-card tile/row, shared by mosaic and list so both say the
/// same thing in the same order: artwork first (full column width in
/// the mosaic, large thumbnail in the list), then name, set/number,
/// copies and cached price. Text lines reserve their space so rows
/// stay normalized whatever the name length or price state. Pure
/// presentation: the parent wraps it in the detail tap target.
/// Every color comes from the active theme palette.
struct MyCollectionCardView: View {
    @Environment(\.appTheme) private var appTheme

    let item: MyCollectionDisplayItem
    let layout: PTLCollectionLayout

    private var summary: CardSummary { item.representative.summary }

    var body: some View {
        Group {
            if layout == .grid {
                gridCard
            } else {
                listCard
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(
            background: appTheme.palette.surface,
            cornerRadius: appTheme.gridCardRadius,
            // One shadow per cell (slice J): the artwork carries
            // it, the surface adds no second offscreen pass.
            shadow: .none
        )
        .contentShape(RoundedRectangle(cornerRadius: appTheme.gridCardRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var gridCard: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            artwork
            nameText(font: PTLTypography.subheadlineSemibold)
            setText
            footerLine
        }
        .padding(PTLSpacing.sm)
    }

    private var listCard: some View {
        HStack(alignment: .top, spacing: PTLSpacing.md) {
            artwork
                .frame(width: 88)
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                nameText(font: PTLTypography.headline)
                setText
                if let illustrator = summary.illustrator, !illustrator.isEmpty {
                    Text(verbatim: illustrator)
                        .font(PTLTypography.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .lineLimit(1)
                }
                footerLine
            }
            Spacer(minLength: 0)
        }
        .padding(PTLSpacing.md)
    }

    // MARK: - Artwork

    /// While the artwork loads the slot shows a static placeholder
    /// (per-cell shimmer animations cost a GeometryReader + looping
    /// animation per visible cell while scrolling, slice J); a printing
    /// with no artwork (or a failed load) keeps the set/number
    /// placeholder instead of a blank hole.
    private var artwork: some View {
        Group {
            if let url = summary.images.front {
                CachedAsyncImage(url: url, bucket: .thumbnail) { phase in
                    switch phase {
                    case .empty:
                        placeholderShape // static: no per-cell shimmer animation while scrolling (slice J)
                    case let .success(image):
                        image
                            .resizable()
                            .scaledToFit()
                    case .failure:
                        artworkPlaceholder
                    @unknown default:
                        artworkPlaceholder
                    }
                }
            } else {
                artworkPlaceholder
            }
        }
        .aspectRatio(0.716, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
        .ptlCardArtworkShadow()
        .accessibilityHidden(true)
    }

    private var placeholderShape: some View {
        RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
            .fill(appTheme.palette.surfaceMuted)
    }

    private var artworkPlaceholder: some View {
        placeholderShape.overlay {
            VStack(spacing: PTLSpacing.xs) {
                Image(systemName: "rectangle.stack")
                    .font(.title3)
                    .foregroundStyle(appTheme.palette.accentText)
                Text(verbatim: setLineText)
                    .font(PTLTypography.captionSemibold)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(PTLSpacing.xs)
        }
    }

    // MARK: - Essential lines

    private func nameText(font: Font) -> some View {
        Text(verbatim: summary.name)
            .font(font)
            .foregroundStyle(appTheme.palette.textPrimary)
            .lineLimit(2, reservesSpace: true)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var setText: some View {
        Text(verbatim: setLineText)
            .font(PTLTypography.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
            .lineLimit(1, reservesSpace: true)
            .minimumScaleFactor(0.8)
    }

    private var setLineText: String {
        let abbreviation = summary.setAbbreviation.isEmpty
            ? summary.setCode.uppercased() : summary.setAbbreviation
        return "\(abbreviation) · \(summary.collectorNumber.full)"
    }

    /// Copies badge, variants badge (grouped only) and price. A
    /// missing price is a dash, never 0,00 and never a blank that
    /// would change the card height.
    private var footerLine: some View {
        HStack(spacing: PTLSpacing.xs) {
            badge(
                text: L10n.MyCollection.copiesBadge(item.totalCopies),
                foreground: appTheme.palette.accentText,
                background: appTheme.palette.accentSoft
            )
            if item.variantCount > 1 {
                badge(
                    text: L10n.MyCollection.variantsBadge(item.variantCount),
                    foreground: appTheme.palette.successText,
                    background: appTheme.palette.successSoft
                )
            }
            Spacer(minLength: 0)
            Text(verbatim: priceText)
                .font(PTLTypography.captionSemibold)
                .foregroundStyle(
                    item.priceEUR == nil
                        ? appTheme.palette.textSecondary
                        : appTheme.palette.textPrimary
                )
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private func badge(text: String, foreground: Color, background: Color) -> some View {
        Text(verbatim: text)
            .font(PTLTypography.badge)
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, PTLSpacing.xs)
            .padding(.vertical, PTLSpacing.xxs)
            .background(background, in: Capsule())
    }

    private var priceText: String {
        guard let priceEUR = item.priceEUR else { return "—" }
        return priceEUR.formatted(.currency(code: "EUR"))
    }

    private var accessibilityText: String {
        var parts = [
            L10n.MyCollection.cardAccessibility(
                name: summary.name, setLine: setLineText, copies: item.totalCopies
            )
        ]
        if item.variantCount > 1 {
            parts.append(L10n.MyCollection.variantsBadge(item.variantCount))
        }
        if item.priceEUR != nil {
            parts.append(priceText)
        }
        if let illustrator = summary.illustrator, !illustrator.isEmpty {
            parts.append(illustrator)
        }
        return parts.joined(separator: ", ")
    }
}
