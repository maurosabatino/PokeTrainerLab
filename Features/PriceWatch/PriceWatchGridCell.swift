import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Compatibility shim for the pre-redesign mosaic cell.
///
/// The watchlist itself renders `PriceWatchCardView` directly (list
/// and mosaic, artwork from the batch summary lookup). This file
/// stays because the push snapshot does not propagate deletions:
/// without it the old cell would survive on the remote as dead code
/// with static colors and unfiltered marketplace links. The old
/// initializer is preserved and delegates to the new card, so any
/// resurfaced call site compiles and renders the redesign; the
/// only thing it cannot show is artwork, which the old API never
/// carried (the card falls back to its set/number placeholder).
struct PriceWatchGridCell: View {
    @Environment(\.marketplacePreferencesStore) private var marketplaceStore
    @State private var presentedLink: MarketplaceLinkItem?

    let item: PriceWatchItem
    let cachedPriceEUR: Double?
    let cardTraderPriceEUR: Double?
    let isBelowThreshold: Bool
    let onOpen: () -> Void
    let onRemove: () -> Void

    private var marketplacePreferences: MarketplacePreferences {
        marketplaceStore?.preferences ?? .default
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onOpen) {
                PriceWatchCardView(
                    item: item,
                    summary: nil,
                    cachedPriceEUR: cachedPriceEUR,
                    cardTraderState: cardTraderState,
                    isBelowThreshold: isBelowThreshold,
                    layout: .grid,
                    selection: marketplacePreferences
                        .selection(for: item.language)
                )
            }
            .buttonStyle(.plain)
            PriceWatchCardOverflowMenu(
                item: item,
                showsConfirmPrinting: false,
                marketplacePreferences: marketplacePreferences,
                onEditThreshold: onOpen,
                onConfirmPrinting: {},
                onRemove: onRemove,
                onOpenMarketplaceLink: { presentedLink = $0 }
            )
            .padding(PTLSpacing.xxs)
        }
        .contextMenu {
            PriceWatchCardMenuContent(
                item: item,
                showsConfirmPrinting: false,
                marketplacePreferences: marketplacePreferences,
                onEditThreshold: onOpen,
                onConfirmPrinting: {},
                onRemove: onRemove,
                onOpenMarketplaceLink: { presentedLink = $0 }
            )
        }
        .sheet(item: $presentedLink) { link in
            MarketplaceSafariView(url: link.url)
                .ignoresSafeArea()
        }
    }

    private var cardTraderState: PriceWatchCardTraderState {
        guard let cardTraderPriceEUR, cardTraderPriceEUR.isFinite,
              cardTraderPriceEUR > 0 else { return .notChecked }
        return .price(cardTraderPriceEUR)
    }
}
