import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Mosaic cell for one missing card: artwork, name, missing quantity,
/// owned/required copies and the stored unit price. Marketplace search
/// links (the only action list rows offer) stay reachable from the
/// overflow menu and the context menu.
struct ShoppingListGridCell: View {
    @Environment(\.appTheme) private var appTheme

    let line: PurchasePlanLine
    let card: PokemonCard?

    private var item: ShoppingListItem { line.item }

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            artwork
            Text(item.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
                .lineLimit(2)
                .frame(minHeight: 36, alignment: .topLeading)
            HStack(spacing: PTLSpacing.xs) {
                PTLBadge(
                    "−\(item.missing)",
                    foreground: PTLColors.warning,
                    background: appTheme.palette.tint
                )
                if let card {
                    Text(verbatim: "\(card.setAbbreviation) · \(card.collectorNumber.full)")
                        .font(.caption)
                        .foregroundStyle(PTLColors.secondaryText)
                        .lineLimit(1)
                }
            }
            Text(L10n.Decks.Shopping.ownedRequired(owned: item.owned, required: item.required))
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
                .lineLimit(2)
            priceLine
        }
        .padding(PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            appTheme.palette.surface,
            in: RoundedRectangle(cornerRadius: appTheme.gridCardRadius)
        )
        .overlay(alignment: .topTrailing) { marketplaceMenu }
        .contextMenu { marketplaceLinks }
    }

    private var artwork: some View {
        CachedAsyncImage(url: card?.images.front, bucket: .thumbnail) { phase in
            switch phase {
            case let .success(image):
                image
                    .resizable()
                    .scaledToFit()
            default:
                Image(systemName: "rectangle.portrait.on.rectangle.portrait")
                    .font(.title3)
                    .foregroundStyle(appTheme.palette.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(appTheme.palette.tint)
            }
        }
        .aspectRatio(0.716, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var priceLine: some View {
        if let unitPrice = line.unitPriceEUR {
            Text(unitPrice.formatted(.currency(code: "EUR")))
                .font(.caption.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
                .lineLimit(1)
            if let fitsBudget = line.fitsBudget {
                Text(fitsBudget ? L10n.Decks.Shopping.fitsBudget : L10n.Decks.Shopping.overBudget)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(fitsBudget ? PTLColors.accentText : PTLColors.warning)
                    .lineLimit(1)
            }
        } else {
            Text(L10n.Decks.Shopping.noPrice)
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
                .lineLimit(1)
        }
    }

    private var marketplaceMenu: some View {
        Menu {
            marketplaceLinks
        } label: {
            Image(systemName: "ellipsis.circle.fill")
                .font(.title3)
                .foregroundStyle(PTLColors.accentText)
                .padding(PTLSpacing.xxs)
        }
        .accessibilityLabel(L10n.Common.moreActions)
        .accessibilityIdentifier("shopping.marketplaceMenu")
    }

    @ViewBuilder
    private var marketplaceLinks: some View {
        ForEach(MarketplaceSearch.allCases, id: \.self) { marketplace in
            if let url = marketplace.searchURL(cardName: item.name) {
                Link(destination: url) {
                    Label(
                        L10n.Decks.Shopping.searchOn(marketplace.displayName),
                        systemImage: "arrow.up.right.square"
                    )
                }
            }
        }
    }
}
