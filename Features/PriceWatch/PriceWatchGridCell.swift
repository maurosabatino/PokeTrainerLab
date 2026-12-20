import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Mosaic cell for one watched card: artwork placeholder (the watchlist
/// model stores no image URL), name, best known price, threshold and
/// below-threshold state. Tapping opens the full list row in a sheet, so
/// threshold editing, CardTrader confirmation, marketplace links and
/// removal stay reachable; links and removal are also in the context menu.
struct PriceWatchGridCell: View {
    let item: PriceWatchItem
    let cachedPriceEUR: Double?
    let cardTraderPriceEUR: Double?
    let isBelowThreshold: Bool
    let onOpen: () -> Void
    let onRemove: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                artworkPlaceholder
                Text(item.cardName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)
                    .lineLimit(2, reservesSpace: true)
                Text(priceText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.8)
                Text(thresholdText)
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.8)
                statusLine
            }
            .padding(PTLSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ptlCardSurface(
                background: PTLColors.surfaceMuted,
                cornerRadius: PTLCornerRadius.gridCard,
                shadow: .gridCell
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .contextMenu {
            ForEach(MarketplaceSearch.allCases, id: \.self) { marketplace in
                if let url = marketplace.searchURL(cardName: item.cardName) {
                    Link(destination: url) {
                        Label(marketplace.displayName, systemImage: "arrow.up.right.square")
                    }
                }
            }
            Divider()
            Button(role: .destructive, action: onRemove) {
                Label(L10n.PriceWatch.remove, systemImage: "trash")
            }
        }
    }

    /// No image URL is stored on `PriceWatchItem`, so the mosaic shows the
    /// same honest placeholder style as card thumbnails instead of
    /// inventing artwork: set code and collector number identify the card.
    private var artworkPlaceholder: some View {
        RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
            .fill(PTLColors.cardSlotPlaceholderBackground)
            .aspectRatio(0.716, contentMode: .fit)
            .overlay {
                VStack(spacing: PTLSpacing.xs) {
                    Image(systemName: "tag")
                        .font(.title3)
                        .foregroundStyle(PTLColors.cardSlotPlaceholderText)
                    Text(verbatim: "\(item.setCode.uppercased()) \(item.collectorNumber)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(PTLColors.cardSlotPlaceholderText)
                        .lineLimit(1)
                }
                .padding(PTLSpacing.xs)
            }
            .ptlCardArtworkShadow()
    }

    @ViewBuilder
    private var statusLine: some View {
        if isBelowThreshold {
            Label(L10n.PriceWatch.belowThreshold, systemImage: "arrow.down.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(PTLColors.success)
                .lineLimit(1)
        } else {
            Text(verbatim: " ")
                .font(.caption)
                .accessibilityHidden(true)
        }
    }

    private var priceText: String {
        if let cachedPriceEUR {
            return L10n.PriceWatch.cachedPrice(cachedPriceEUR.formatted(.currency(code: "EUR")))
        }
        if let cardTraderPriceEUR {
            return L10n.CardTrader.watchPrice(cardTraderPriceEUR.formatted(.currency(code: "EUR")))
        }
        return L10n.PriceWatch.noCachedPrice
    }

    private var thresholdText: String {
        "\(L10n.PriceWatch.threshold): \(item.thresholdEUR.formatted(.currency(code: "EUR")))"
    }

    private var accessibilityText: String {
        var parts = [
            item.cardName,
            "\(item.setCode.uppercased()) \(item.collectorNumber)",
            priceText,
            thresholdText
        ]
        if isBelowThreshold {
            parts.append(L10n.PriceWatch.belowThreshold)
        }
        return parts.joined(separator: ", ")
    }
}
