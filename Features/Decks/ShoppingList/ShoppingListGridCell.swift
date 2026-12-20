import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Mosaic cell for one missing card, artwork-first
/// (`PTLCardGridLayout`): the card image fills the cell and the
/// buying info (name, missing quantity, owned/required copies,
/// stored unit price and budget fit) floats in the discreet bottom
/// overlay with every line reserved, so heights stay normalized.
/// Marketplace search links (the only action list rows offer) stay
/// reachable from the overflow menu and the context menu.
struct ShoppingListGridCell: View {
    @Environment(\.appTheme) private var appTheme

    let line: PurchasePlanLine
    let card: PokemonCard?

    private var item: ShoppingListItem { line.item }

    var body: some View {
        artwork
            .overlay(alignment: .bottom) {
                PTLCardGridInfoOverlay {
                    VStack(alignment: .leading, spacing: PTLCardGridLayout.infoSpacing) {
                        Text(item.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textPrimary)
                            .lineLimit(PTLCardGridLayout.nameLineLimit, reservesSpace: true)
                        HStack(spacing: PTLSpacing.xxs) {
                            PTLBadge(
                                "−\(item.missing)",
                                foreground: appTheme.palette.warning,
                                background: appTheme.palette.tint
                            )
                            if let card {
                                Text(verbatim: "\(card.setAbbreviation) · \(card.collectorNumber.full)")
                                    .font(.caption2)
                                    .foregroundStyle(appTheme.palette.textSecondary)
                                    .lineLimit(PTLCardGridLayout.metadataLineLimit)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        Text(L10n.Decks.Shopping.ownedRequired(owned: item.owned, required: item.required))
                            .font(.caption2)
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .lineLimit(PTLCardGridLayout.metadataLineLimit, reservesSpace: true)
                            .minimumScaleFactor(0.8)
                        priceLine
                    }
                }
            }
            .frame(maxWidth: .infinity)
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
        .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius))
        .ptlCardArtworkShadow()
        .accessibilityHidden(true)
    }

    private var priceLine: some View {
        HStack(spacing: PTLSpacing.xxs) {
            if let unitPrice = line.unitPriceEUR {
                Text(unitPrice.formatted(.currency(code: "EUR")))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
            } else {
                Text(L10n.Decks.Shopping.noPrice)
                    .font(.caption2)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            Text(
                (line.fitsBudget ?? true)
                    ? L10n.Decks.Shopping.fitsBudget
                    : L10n.Decks.Shopping.overBudget
            )
            .font(.caption2.weight(.semibold))
            .foregroundStyle(
                (line.fitsBudget ?? true) ? appTheme.palette.accentText : appTheme.palette.warning
            )
            .opacity(line.fitsBudget == nil ? 0 : 1)
            .accessibilityHidden(line.fitsBudget == nil)
        }
        .lineLimit(PTLCardGridLayout.metadataLineLimit, reservesSpace: true)
        .minimumScaleFactor(0.8)
    }

    private var marketplaceMenu: some View {
        Menu {
            marketplaceLinks
        } label: {
            Image(systemName: "ellipsis.circle.fill")
                .font(.title3)
                .foregroundStyle(appTheme.palette.accentText)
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
