import Foundation

/// Evaluates watches against stored pricing snapshots only.
/// The compared price is the Cardmarket EUR `low` when present, else the
/// trend, else the average: declared in the UI, never converted from USD
/// and never presented as a live offer (shipping/fees excluded).
public struct EvaluatePriceWatchUseCase: Sendable {
    public init() {}

    public func cachedPriceEUR(pricing: CardPricing?) -> Double? {
        guard let pricing else { return nil }
        // A zero/non-positive cached figure is how the source says
        // "no price", never a real price: it must not win over a real
        // trend/average in the same entry, nor read as below any
        // threshold (Gengar cached at 0,00 EUR vs a 46 EUR threshold
        // while the real Zero minimum was 49,63 EUR).
        let candidates = pricing.entries
            .filter { $0.market == .cardmarket && $0.currencyCode.uppercased() == "EUR" }
            .compactMap { entry in
                [entry.low, entry.trend, entry.average]
                    .compactMap { $0 }
                    .first { $0.isFinite && $0 > 0 }
            }
        return candidates.min()
    }

    /// The cached price is a Cardmarket price, so a watch whose
    /// catalog has Cardmarket disabled never alerts from it,
    /// however low the stale cache sits.
    public func execute(
        items: [PriceWatchItem],
        pricingByVariantID: [String: CardPricing],
        preferences: MarketplacePreferences = .default
    ) -> [PriceWatchAlert] {
        items.compactMap { item in
            guard preferences.isEnabled(.cardmarket, for: item.language),
                  item.thresholdEUR.isFinite, item.thresholdEUR > 0,
                  let pricing = pricingByVariantID[item.variantID],
                  let price = cachedPriceEUR(pricing: pricing),
                  price.isFinite, price > 0,
                  price <= item.thresholdEUR else { return nil }
            return PriceWatchAlert(item: item, priceEUR: price, refreshedAt: pricing.refreshedAt)
        }
        .sorted { $0.item.cardName.lowercased() < $1.item.cardName.lowercased() }
    }

    /// Alerts worth a local notification: below threshold and not already
    /// notified at this (or a lower) price.
    public func notifiableAlerts(
        items: [PriceWatchItem],
        pricingByVariantID: [String: CardPricing],
        preferences: MarketplacePreferences = .default
    ) -> [PriceWatchAlert] {
        execute(
            items: items, pricingByVariantID: pricingByVariantID,
            preferences: preferences
        ).filter { alert in
            // A legacy guard persisted by the zero-price bug (0 or
            // negative) is not a notified price: treating it as one
            // would suppress every real alert forever.
            guard let last = alert.item.lastNotifiedPriceEUR,
                  last.isFinite, last > 0 else { return true }
            return alert.priceEUR < last
        }
    }
}
