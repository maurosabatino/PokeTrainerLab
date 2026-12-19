import Foundation

/// Evaluates watches against stored pricing snapshots only.
/// The compared price is the Cardmarket EUR `low` when present, else the
/// trend, else the average: declared in the UI, never converted from USD
/// and never presented as a live offer (shipping/fees excluded).
public struct EvaluatePriceWatchUseCase: Sendable {
    public init() {}

    public func cachedPriceEUR(pricing: CardPricing?) -> Double? {
        guard let pricing else { return nil }
        let candidates = pricing.entries
            .filter { $0.market == .cardmarket && $0.currencyCode.uppercased() == "EUR" }
            .compactMap { entry in entry.low ?? entry.trend ?? entry.average }
            .filter { $0.isFinite && $0 >= 0 }
        return candidates.min()
    }

    public func execute(
        items: [PriceWatchItem],
        pricingByVariantID: [String: CardPricing]
    ) -> [PriceWatchAlert] {
        items.compactMap { item in
            guard item.thresholdEUR.isFinite, item.thresholdEUR > 0,
                  let pricing = pricingByVariantID[item.variantID],
                  let price = cachedPriceEUR(pricing: pricing),
                  price <= item.thresholdEUR else { return nil }
            return PriceWatchAlert(item: item, priceEUR: price, refreshedAt: pricing.refreshedAt)
        }
        .sorted { $0.item.cardName.lowercased() < $1.item.cardName.lowercased() }
    }

    /// Alerts worth a local notification: below threshold and not already
    /// notified at this (or a lower) price.
    public func notifiableAlerts(
        items: [PriceWatchItem],
        pricingByVariantID: [String: CardPricing]
    ) -> [PriceWatchAlert] {
        execute(items: items, pricingByVariantID: pricingByVariantID).filter { alert in
            guard let last = alert.item.lastNotifiedPriceEUR else { return true }
            return alert.priceEUR < last
        }
    }
}
