import Foundation

public struct CardPricing: Sendable, Hashable, Identifiable, Codable {
    public var id: String {
        variantID
    }

    public let variantID: String
    public let language: CardLanguage
    public let sourceProvider: CardSourceProvider
    public let refreshedAt: String?
    public let entries: [CardPriceEntry]
    /// Exact local printing ID -> Cardmarket product. Nil means the feed
    /// had no detailed variant rows; an empty map means none was verified.
    public let cardmarketProductIDsByPrinting: [String: Int]?
    /// Exact provider-supplied blueprint IDs for this printing, independent of BYOK.
    public let cardTraderBlueprintIDsByPrinting: [String: Int]?
    /// Explicit unverified source association; nil for historical caches.
    public let cardmarketIdentityUnverified: Bool?

    public init(
        variantID: String,
        language: CardLanguage,
        sourceProvider: CardSourceProvider,
        refreshedAt: String? = nil,
        entries: [CardPriceEntry],
        cardmarketProductIDsByPrinting: [String: Int]? = nil,
        cardTraderBlueprintIDsByPrinting: [String: Int]? = nil,
        cardmarketIdentityUnverified: Bool? = nil
    ) {
        self.variantID = variantID
        self.language = language
        self.sourceProvider = sourceProvider
        self.refreshedAt = refreshedAt
        self.entries = entries
        self.cardmarketProductIDsByPrinting = cardmarketProductIDsByPrinting
        self.cardTraderBlueprintIDsByPrinting = cardTraderBlueprintIDsByPrinting
        self.cardmarketIdentityUnverified = cardmarketIdentityUnverified
    }
}

public enum CardPriceMarket: String, Sendable, Hashable, Codable, CaseIterable {
    case cardmarket
    case tcgPlayer
}

public struct CardPriceEntry: Sendable, Hashable, Codable {
    public let market: CardPriceMarket
    public let currencyCode: String
    public let productID: String?
    public let variant: String?
    public let updatedAt: String?
    public let low: Double?
    public let mid: Double?
    public let high: Double?
    public let average: Double?
    public let trend: Double?
    public let marketPrice: Double?
    public let directLow: Double?
    public let average1: Double?
    public let average7: Double?
    public let average30: Double?

    public init(
        market: CardPriceMarket,
        currencyCode: String,
        productID: String? = nil,
        variant: String? = nil,
        updatedAt: String? = nil,
        low: Double? = nil,
        mid: Double? = nil,
        high: Double? = nil,
        average: Double? = nil,
        trend: Double? = nil,
        marketPrice: Double? = nil,
        directLow: Double? = nil,
        average1: Double? = nil,
        average7: Double? = nil,
        average30: Double? = nil
    ) {
        self.market = market
        self.currencyCode = currencyCode
        self.productID = productID
        self.variant = variant
        self.updatedAt = updatedAt
        self.low = low
        self.mid = mid
        self.high = high
        self.average = average
        self.trend = trend
        self.marketPrice = marketPrice
        self.directLow = directLow
        self.average1 = average1
        self.average7 = average7
        self.average30 = average30
    }
}


/// Guards an unresolved Cardmarket product/printing association. A large
/// disparity alone is not proof of an incorrect price: it warrants hiding
/// an aggregate only when the catalog also contains a named promotional
/// stamp, for which the marketplace has a separate product identity.
public enum CardmarketPrintingSafety {
    public static func isNamedPromoSibling(_ id: String, baseID: String) -> Bool {
        guard id.hasPrefix(baseID + "__") else { return false }
        let suffix = id.dropFirst(baseID.count + 2)
        return suffix.split(separator: "+").contains {
            $0.hasPrefix("stamp-") && $0 != "stamp-1st-edition"
        }
    }

    /// The one-day average is a lower-confidence signal than verified
    /// identity evidence. Require both the low and trend to disagree by
    /// an order of magnitude; do not infer a corrected price from it.
    public static func hasSuspectAggregate(_ entries: [CardPriceEntry]) -> Bool {
        entries.contains { entry in
            guard entry.market == .cardmarket,
                  entry.variant == nil || entry.variant == "normal" || entry.variant == "standard",
                  let low = entry.low, let trend = entry.trend, let daily = entry.average1,
                  low.isFinite, trend.isFinite, daily.isFinite, daily > 0 else { return false }
            return low / daily > 10 && trend / daily > 10
        }
    }

    /// Remove only Cardmarket prices and links. Preserve other sources,
    /// exact CardTrader mappings and timestamps. Empty IDs intentionally
    /// disable the fallback from an older aggregate product ID.
    public static func quarantine(_ pricing: CardPricing) -> CardPricing {
        CardPricing(variantID: pricing.variantID, language: pricing.language,
                    sourceProvider: pricing.sourceProvider, refreshedAt: pricing.refreshedAt,
                    entries: pricing.entries.filter { $0.market != .cardmarket },
                    cardmarketProductIDsByPrinting: [:],
                    cardTraderBlueprintIDsByPrinting: pricing.cardTraderBlueprintIDsByPrinting,
                    cardmarketIdentityUnverified: true)
    }
}
