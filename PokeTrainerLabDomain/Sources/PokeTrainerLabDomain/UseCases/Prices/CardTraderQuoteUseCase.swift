import Foundation

/// Reduces raw marketplace offers to a `CardTraderQuote`: only
/// Zero-eligible (`can_sell_via_hub`), EUR-priced, in-stock offers whose
/// condition matches the user's preference, cheapest first. Offers in
/// other currencies are counted but never converted or ranked, because
/// the app has no honest exchange rate to apply.
public struct BuildCardTraderQuoteUseCase: Sendable {
    /// Offers kept in the quote; enough for deck-cost quantity maths
    /// (a deck needs at most a handful of copies) without persisting
    /// the whole marketplace page in the cache.
    public static let maximumKeptOffers = 24

    public init() {}

    public func execute(
        request: CardTraderQuoteRequest,
        offers: [CardTraderOffer],
        fetchedAt: Date
    ) -> CardTraderQuote {
        let matching = offers.filter { offer in
            offer.blueprintID == request.blueprintID
                && offer.isZeroEligible
                && offer.quantity > 0
                && offer.priceEUR != nil
                && request.condition.accepts(rawCondition: offer.rawCondition)
        }
        let sorted = matching.sorted { lhs, rhs in
            if lhs.priceCents != rhs.priceCents { return lhs.priceCents < rhs.priceCents }
            return (lhs.sellerUsername ?? "") < (rhs.sellerUsername ?? "")
        }
        return CardTraderQuote(
            blueprintID: request.blueprintID,
            languageCode: request.languageCode,
            condition: request.condition,
            zeroOffers: Array(sorted.prefix(Self.maximumKeptOffers)),
            totalOfferCount: offers.count,
            zeroOfferCount: offers.filter(\.isZeroEligible).count,
            fetchedAt: fetchedAt,
            isFromDeviceCache: false
        )
    }
}

/// One missing-card line for the deck-completion cost. `quote` is nil
/// when the card could not be priced (no mapping, ambiguous mapping,
/// API error): the line stays declared unpriced, never estimated.
public struct CardTraderDeckCostLineInput: Sendable, Hashable {
    public let deckLimitID: String
    public let name: String
    public let missingCopies: Int
    public let quote: CardTraderQuote?

    public init(
        deckLimitID: String, name: String, missingCopies: Int,
        quote: CardTraderQuote?
    ) {
        self.deckLimitID = deckLimitID
        self.name = name
        self.missingCopies = missingCopies
        self.quote = quote
    }
}

public struct CardTraderDeckCostLine: Sendable, Hashable, Identifiable {
    public var id: String { deckLimitID }
    public let deckLimitID: String
    public let name: String
    public let missingCopies: Int
    /// Cheapest Zero unit price, when any matching offer exists.
    public let minimumUnitPriceEUR: Double?
    /// Cost of the missing copies bought cheapest-first across the
    /// Zero offers' quantities. Nil when unpriced; when Zero stock
    /// covers only part of the copies it prices that part and
    /// `coveredCopies` says how many, instead of pretending the rest
    /// costs the same.
    public let coveredCostEUR: Double?
    public let coveredCopies: Int

    public var isFullyCovered: Bool { coveredCopies >= missingCopies }
}

public struct CardTraderDeckCost: Sendable, Hashable {
    public let lines: [CardTraderDeckCostLine]
    /// Sum of covered costs only. Read with `unpricedLineCount` and
    /// `partiallyCoveredLineCount`: it is a floor, not a promise, and
    /// excludes Zero hub/shipping fees the API does not expose.
    public let coveredTotalEUR: Double
    public let unpricedLineCount: Int
    public let partiallyCoveredLineCount: Int
    /// Oldest fetch time among priced lines, for the cache disclaimer.
    public let oldestFetchedAt: Date?
}

/// Deck-completion cost from Zero offers: per missing card, buy the
/// needed copies cheapest-first across sellers (respecting each
/// offer's quantity), then sum what is actually covered.
public struct ComputeCardTraderDeckCostUseCase: Sendable {
    public init() {}

    public func execute(lines inputs: [CardTraderDeckCostLineInput]) -> CardTraderDeckCost {
        var lines: [CardTraderDeckCostLine] = []
        var total = 0.0
        var unpriced = 0
        var partial = 0
        var oldest: Date?
        for input in inputs where input.missingCopies > 0 {
            guard let quote = input.quote, quote.minimumZeroPriceEUR != nil else {
                unpriced += 1
                lines.append(CardTraderDeckCostLine(
                    deckLimitID: input.deckLimitID, name: input.name,
                    missingCopies: input.missingCopies,
                    minimumUnitPriceEUR: nil, coveredCostEUR: nil, coveredCopies: 0
                ))
                continue
            }
            var remaining = input.missingCopies
            var cost = 0.0
            // Really-priced offers only, cheapest first, even for a
            // cached quote whose stored order predates that rule.
            let pricedOffers = quote.zeroOffers
                .filter { $0.priceEUR != nil }
                .sorted { ($0.priceEUR ?? .infinity) < ($1.priceEUR ?? .infinity) }
            for offer in pricedOffers where remaining > 0 {
                guard let unit = offer.priceEUR else { continue }
                let taken = min(remaining, offer.quantity)
                cost += unit * Double(taken)
                remaining -= taken
            }
            let covered = input.missingCopies - remaining
            if covered < input.missingCopies { partial += 1 }
            total += cost
            if let current = oldest {
                oldest = min(current, quote.fetchedAt)
            } else {
                oldest = quote.fetchedAt
            }
            lines.append(CardTraderDeckCostLine(
                deckLimitID: input.deckLimitID, name: input.name,
                missingCopies: input.missingCopies,
                minimumUnitPriceEUR: quote.minimumZeroPriceEUR,
                coveredCostEUR: cost, coveredCopies: covered
            ))
        }
        return CardTraderDeckCost(
            lines: lines, coveredTotalEUR: total,
            unpricedLineCount: unpriced,
            partiallyCoveredLineCount: partial,
            oldestFetchedAt: oldest
        )
    }
}

/// A watched card whose CardTrader Zero minimum is at/under threshold.
public struct CardTraderWatchAlert: Sendable, Hashable, Identifiable {
    public var id: String { item.variantID }
    public let item: PriceWatchItem
    public let priceEUR: Double
    public let fetchedAt: Date

    public init(item: PriceWatchItem, priceEUR: Double, fetchedAt: Date) {
        self.item = item
        self.priceEUR = priceEUR
        self.fetchedAt = fetchedAt
    }
}

/// Evaluates watches against CardTrader Zero quotes, mirroring
/// `EvaluatePriceWatchUseCase` for the Cardmarket cache: same
/// threshold, separate last-notified price so the two sources never
/// suppress each other's alerts.
public struct EvaluateCardTraderWatchUseCase: Sendable {
    public init() {}

    /// A watch whose catalog has CardTrader disabled never alerts
    /// from a Zero quote, however low a previously fetched minimum
    /// sits.
    public func execute(
        items: [PriceWatchItem],
        quotesByVariantID: [String: CardTraderQuote],
        preferences: MarketplacePreferences = .default
    ) -> [CardTraderWatchAlert] {
        items.compactMap { item in
            guard preferences.isEnabled(.cardTrader, for: item.language),
                  item.thresholdEUR.isFinite, item.thresholdEUR > 0,
                  let quote = quotesByVariantID[item.variantID],
                  let price = quote.minimumZeroPriceEUR,
                  price.isFinite, price > 0,
                  price <= item.thresholdEUR else { return nil }
            return CardTraderWatchAlert(
                item: item, priceEUR: price, fetchedAt: quote.fetchedAt
            )
        }
        .sorted { $0.item.cardName.lowercased() < $1.item.cardName.lowercased() }
    }

    public func notifiableAlerts(
        items: [PriceWatchItem],
        quotesByVariantID: [String: CardTraderQuote],
        preferences: MarketplacePreferences = .default
    ) -> [CardTraderWatchAlert] {
        execute(
            items: items, quotesByVariantID: quotesByVariantID,
            preferences: preferences
        ).filter { alert in
            // Same legacy zero-guard rule as the Cardmarket evaluator.
            guard let last = alert.item.lastNotifiedCardTraderPriceEUR,
                  last.isFinite, last > 0 else { return true }
            return alert.priceEUR < last
        }
    }
}
