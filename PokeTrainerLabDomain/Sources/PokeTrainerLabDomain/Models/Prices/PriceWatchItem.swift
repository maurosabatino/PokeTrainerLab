import Foundation

/// One watched card with a EUR threshold. Prices come only from pricing
/// snapshots already stored in the app (TCGDex/Cardmarket cache, refreshed
/// through the existing provider on explicit user action): the watchlist
/// adds no scraping and no new network route.
public struct PriceWatchItem: Sendable, Hashable, Identifiable, Codable {
    public var id: String { variantID }
    public let variantID: String
    public let cardName: String
    public let setCode: String
    public let collectorNumber: String
    public let language: CardLanguage
    /// Whether the printing came from TCGDex (the only source with stored
    /// pricing); other sources stay watchable but honestly unpriced.
    public let hasStoredPricingSource: Bool
    public var thresholdEUR: Double
    public let createdAt: Date
    /// Last price a notification was sent for, so the same cached price
    /// never notifies twice; a further drop notifies again.
    public var lastNotifiedPriceEUR: Double?
    /// Same guard for CardTrader Zero alerts, kept separate so the two
    /// price sources never suppress each other's notifications.
    /// Optional, so watchlists saved before CardTrader decode as nil.
    public var lastNotifiedCardTraderPriceEUR: Double?

    public init(
        variantID: String, cardName: String, setCode: String, collectorNumber: String,
        language: CardLanguage, hasStoredPricingSource: Bool, thresholdEUR: Double,
        createdAt: Date = Date(), lastNotifiedPriceEUR: Double? = nil,
        lastNotifiedCardTraderPriceEUR: Double? = nil
    ) {
        self.variantID = variantID
        self.cardName = cardName
        self.setCode = setCode
        self.collectorNumber = collectorNumber
        self.language = language
        self.hasStoredPricingSource = hasStoredPricingSource
        self.thresholdEUR = thresholdEUR
        self.createdAt = createdAt
        self.lastNotifiedPriceEUR = lastNotifiedPriceEUR
        self.lastNotifiedCardTraderPriceEUR = lastNotifiedCardTraderPriceEUR
    }

    public init(card: PokemonCard, thresholdEUR: Double, createdAt: Date = Date()) {
        self.init(
            variantID: card.id,
            cardName: card.name,
            setCode: card.setCode,
            collectorNumber: card.collectorNumber.numerator,
            language: card.language,
            hasStoredPricingSource: card.sourceMetadata.provider == .tcgDex,
            thresholdEUR: thresholdEUR,
            createdAt: createdAt
        )
    }

    /// Remote id the existing pricing provider keys on.
    public var pricingRemoteID: String { "\(setCode)-\(collectorNumber)" }
}

public protocol PriceWatchRepository: Sendable {
    func watchItems() async throws -> [PriceWatchItem]
    func save(_ item: PriceWatchItem) async throws
    /// Batch save (bulk watchlist): one write for the whole selection.
    func saveAll(_ items: [PriceWatchItem]) async throws
    func deleteWatchItem(variantID: String) async throws
}

extension PriceWatchRepository {
    public func saveAll(_ items: [PriceWatchItem]) async throws {
        for item in items { try await save(item) }
    }
}

extension PriceWatchItem {
    /// Threshold change on an existing watch: creation date and the
    /// per-source notification guards survive, so editing a threshold
    /// never re-notifies an already-reported price.
    public func updatingThreshold(_ thresholdEUR: Double) -> PriceWatchItem {
        var copy = self
        copy.thresholdEUR = thresholdEUR
        return copy
    }
}

/// A watch whose cached Cardmarket EUR price is at/under its threshold.
public struct PriceWatchAlert: Sendable, Hashable, Identifiable {
    public var id: String { item.variantID }
    public let item: PriceWatchItem
    public let priceEUR: Double
    public let refreshedAt: String?

    public init(item: PriceWatchItem, priceEUR: Double, refreshedAt: String?) {
        self.item = item
        self.priceEUR = priceEUR
        self.refreshedAt = refreshedAt
    }
}
