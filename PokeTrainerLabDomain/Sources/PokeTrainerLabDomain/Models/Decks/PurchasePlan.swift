import Foundation

/// One line of a purchase plan: a missing card, its estimated unit price
/// from pricing already stored in the app, and where it lands against the
/// budget. `unitPriceEUR` is `nil` when the app holds no usable EUR price
/// for the card; no price is ever invented or converted from another
/// currency.
public struct PurchasePlanLine: Sendable, Hashable, Identifiable {
    public var id: String { item.deckLimitID }

    public let item: ShoppingListItem
    /// Estimated price of one copy in EUR, from the stored Cardmarket
    /// snapshot of the representative printing. Excludes shipping and fees.
    public let unitPriceEUR: Double?
    /// When the stored pricing snapshot was refreshed, when known.
    public let priceRefreshedAt: String?
    /// Cumulative estimated cost including this line, in plan order.
    /// `nil` for unpriced lines and when no budget ordering applies.
    public let cumulativeCostEUR: Double?
    /// Whether this line fits inside the budget in plan order. `nil` when
    /// there is no budget or the line is unpriced.
    public let fitsBudget: Bool?

    public init(
        item: ShoppingListItem,
        unitPriceEUR: Double?,
        priceRefreshedAt: String?,
        cumulativeCostEUR: Double?,
        fitsBudget: Bool?
    ) {
        self.item = item
        self.unitPriceEUR = unitPriceEUR
        self.priceRefreshedAt = priceRefreshedAt
        self.cumulativeCostEUR = cumulativeCostEUR
        self.fitsBudget = fitsBudget
    }

    public var estimatedCostEUR: Double? {
        unitPriceEUR.map { $0 * Double(item.missing) }
    }
}

/// Missing cards priced against an optional budget, cheapest line first so
/// a limited budget covers as many distinct cards as possible. Estimates
/// only: real offers, shipping and fees live on the marketplaces.
public struct PurchasePlan: Sendable, Hashable {
    public let lines: [PurchasePlanLine]
    public let budgetEUR: Double?

    public init(lines: [PurchasePlanLine], budgetEUR: Double?) {
        self.lines = lines
        self.budgetEUR = budgetEUR
    }

    /// Estimated total of the priced lines only.
    public var estimatedTotalEUR: Double {
        lines.compactMap(\.estimatedCostEUR).reduce(0, +)
    }

    public var pricedLineCount: Int {
        lines.filter { $0.unitPriceEUR != nil }.count
    }

    public var unpricedLineCount: Int { lines.count - pricedLineCount }

    /// Budget left after every priced line; negative when over budget.
    /// `nil` without a budget. Unpriced lines are not subtracted.
    public var remainingBudgetEUR: Double? {
        budgetEUR.map { $0 - estimatedTotalEUR }
    }
}

/// Marketplaces the app links out to for a card search. The app only builds
/// a search URL and opens it in the browser: it never scrapes offers and
/// never shows a marketplace price it did not already store.
public enum MarketplaceSearch: String, Sendable, Hashable, CaseIterable {
    case cardTrader
    case cardmarket

    public var displayName: String {
        switch self {
        case .cardTrader: "CardTrader"
        case .cardmarket: "Cardmarket"
        }
    }

    /// Search URL for a card name, percent-encoded through `URLComponents`.
    /// The marketplace decides what matches; the player verifies printing,
    /// language, condition and shipping there before buying.
    public func searchURL(cardName: String) -> URL? {
        let query = cardName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        switch self {
        case .cardTrader:
            components.host = "www.cardtrader.com"
            components.path = "/en-EU/games/pokemon/categories/pokemon-singles/blueprints_search"
            components.queryItems = [URLQueryItem(name: "search", value: query)]
        case .cardmarket:
            components.host = "www.cardmarket.com"
            components.path = "/en/Pokemon/Products/Search"
            components.queryItems = [URLQueryItem(name: "searchString", value: query)]
        }
        return components.url
    }

    /// Search URL honouring the user's condition/language
    /// preferences *where the marketplace search page really
    /// supports them*. Neither search page exposes verified
    /// condition/language URL parameters (Cardmarket's
    /// `language=`/`minCondition=` are product-page offer filters,
    /// and the app stores no verified product-page URL), so today
    /// this returns the plain search URL for both marketplaces
    /// rather than appending parameters that would silently do
    /// nothing. The preferences still filter the CardTrader quote
    /// in card detail, where support is real. Revisit if a
    /// marketplace documents search filters or the app gains a
    /// verified exact card-page link.
    public func searchURL(
        cardName: String,
        preferences: MarketplacePreferences
    ) -> URL? {
        _ = preferences
        return searchURL(cardName: cardName)
    }
}
