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

    public init(
        variantID: String,
        language: CardLanguage,
        sourceProvider: CardSourceProvider,
        refreshedAt: String? = nil,
        entries: [CardPriceEntry],
        cardmarketProductIDsByPrinting: [String: Int]? = nil,
        cardTraderBlueprintIDsByPrinting: [String: Int]? = nil
    ) {
        self.variantID = variantID
        self.language = language
        self.sourceProvider = sourceProvider
        self.refreshedAt = refreshedAt
        self.entries = entries
        self.cardmarketProductIDsByPrinting = cardmarketProductIDsByPrinting
        self.cardTraderBlueprintIDsByPrinting = cardTraderBlueprintIDsByPrinting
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
