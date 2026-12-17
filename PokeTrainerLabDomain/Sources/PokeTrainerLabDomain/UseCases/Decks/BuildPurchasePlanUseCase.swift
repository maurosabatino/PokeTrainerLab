import Foundation

/// Prices a shopping list from pricing snapshots already stored in the app
/// and lays the lines against an optional EUR budget.
///
/// Only EUR Cardmarket entries feed the estimate (the budget currency);
/// USD-only snapshots stay unpriced rather than being converted at an
/// invented rate. Lines are ordered cheapest estimated total first, then
/// by name; unpriced lines go last. With a budget, `fitsBudget` marks the
/// prefix of priced lines the budget covers in that order.
public struct BuildPurchasePlanUseCase: Sendable {
    public struct Input: Sendable {
        public let shoppingList: ShoppingList
        /// Stored pricing by `deckLimitID` of the representative printing.
        public let pricingByDeckLimitID: [String: CardPricing]
        public let budgetEUR: Double?

        public init(
            shoppingList: ShoppingList,
            pricingByDeckLimitID: [String: CardPricing],
            budgetEUR: Double?
        ) {
            self.shoppingList = shoppingList
            self.pricingByDeckLimitID = pricingByDeckLimitID
            self.budgetEUR = budgetEUR
        }
    }

    public init() {}

    public func execute(_ input: Input) -> PurchasePlan {
        let budget = input.budgetEUR.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        let priced = input.shoppingList.items.map { item in
            PricedItem(
                item: item,
                unitPriceEUR: Self.unitPriceEUR(in: input.pricingByDeckLimitID[item.deckLimitID]),
                priceRefreshedAt: input.pricingByDeckLimitID[item.deckLimitID]?.refreshedAt
            )
        }
        let ordered = priced.sorted(by: Self.planOrder)
        var cumulative = 0.0
        let lines = ordered.map { entry -> PurchasePlanLine in
            guard let cost = entry.estimatedCostEUR else {
                return PurchasePlanLine(
                    item: entry.item,
                    unitPriceEUR: nil,
                    priceRefreshedAt: entry.priceRefreshedAt,
                    cumulativeCostEUR: nil,
                    fitsBudget: nil
                )
            }
            cumulative += cost
            return PurchasePlanLine(
                item: entry.item,
                unitPriceEUR: entry.unitPriceEUR,
                priceRefreshedAt: entry.priceRefreshedAt,
                cumulativeCostEUR: budget == nil ? nil : cumulative,
                fitsBudget: budget.map { cumulative <= $0 }
            )
        }
        return PurchasePlan(lines: lines, budgetEUR: budget)
    }

    /// Cheapest estimated line first; unpriced last; name breaks ties so
    /// the order is deterministic.
    private static func planOrder(_ lhs: PricedItem, _ rhs: PricedItem) -> Bool {
        switch (lhs.estimatedCostEUR, rhs.estimatedCostEUR) {
        case let (left?, right?):
            if left != right { return left < right }
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (nil, nil):
            break
        }
        return lhs.item.name.localizedStandardCompare(rhs.item.name) == .orderedAscending
    }

    /// Best EUR estimate from a stored snapshot: the cheapest usable
    /// Cardmarket figure per entry, preferring market/trend over low so a
    /// single outlier listing does not understate the plan.
    private static func unitPriceEUR(in pricing: CardPricing?) -> Double? {
        guard let pricing else { return nil }
        let candidates = pricing.entries
            .filter { $0.market == .cardmarket && $0.currencyCode == "EUR" }
            .compactMap { entry in
                [entry.marketPrice, entry.trend, entry.average, entry.average7, entry.low]
                    .compactMap { $0 }
                    .first { $0.isFinite && $0 >= 0 }
            }
        return candidates.min()
    }

    private struct PricedItem: Sendable {
        let item: ShoppingListItem
        let unitPriceEUR: Double?
        let priceRefreshedAt: String?

        var estimatedCostEUR: Double? {
            unitPriceEUR.map { $0 * Double(item.missing) }
        }
    }
}
