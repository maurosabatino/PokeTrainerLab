import Foundation
import PokeTrainerLabDomain

/// Connection state of an opt-in integration, for the profile system card.
/// Derived from real preferences and stored-key presence only.
enum ProfileIntegrationState: Sendable, Hashable {
    case off
    case enabledWithoutKey
    case connected
}

/// Real system state shown in the profile dashboard. Every field comes
/// from an existing store; nothing here is estimated or invented.
struct ProfileSystemStatus: Sendable, Hashable {
    var syncCompleted: Bool
    var backupAvailable: Bool
    var cardTrader: ProfileIntegrationState
    var gemini: ProfileIntegrationState
    var imageCacheBytes: Int64?
}

/// Aggregated profile dashboard numbers, computed from real local data.
struct ProfileDashboard: Sendable, Hashable {
    var deckCount: Int
    var wins: Int
    var losses: Int
    var ties: Int
    var ownedPrintings: Int
    var totalPrintings: Int
    var missingCopies: Int
    var watchlistCount: Int
    var watchlistBelowThreshold: Int
    var nextEvent: PersonalEvent?
    /// Sum over owned copies with a cached Cardmarket EUR price only.
    var estimatedValueEUR: Double
    var pricedOwnedCopies: Int
    var totalOwnedCopies: Int

    var matchCount: Int { wins + losses + ties }

    var winRate: Double? {
        matchCount > 0 ? Double(wins) / Double(matchCount) : nil
    }

    var collectionProgress: Double {
        totalPrintings > 0 ? Double(ownedPrintings) / Double(totalPrintings) : 0
    }

    static let empty = ProfileDashboard(
        deckCount: 0, wins: 0, losses: 0, ties: 0,
        ownedPrintings: 0, totalPrintings: 0, missingCopies: 0,
        watchlistCount: 0, watchlistBelowThreshold: 0, nextEvent: nil,
        estimatedValueEUR: 0, pricedOwnedCopies: 0, totalOwnedCopies: 0
    )
}

/// Typed input for `ProfileDashboardBuilder`: everything the aggregation
/// needs, loaded by the view model from existing repositories.
struct ProfileDashboardInput: Sendable {
    var decks: [Deck]
    var matches: [MatchRecord]
    var ownedPrintings: Int
    var totalPrintings: Int
    var ownedCopiesByDeckLimitID: [String: Int]
    var watchlistCount: Int
    var watchlistBelowThreshold: Int
    var events: [PersonalEvent]
    var ownerships: [CardOwnership]
    var pricing: [CardPricing]
    var now: Date
}

/// Pure aggregation for the profile dashboard. Deterministic and testable:
/// missing copies use the maximum copies any single deck requires per
/// `deckLimitID` (same rule as the shopping list), and the estimated
/// value only counts owned copies with a cached Cardmarket EUR price,
/// declaring how many copies were actually priced.
enum ProfileDashboardBuilder {
    static func build(_ input: ProfileDashboardInput) -> ProfileDashboard {
        var wins = 0
        var losses = 0
        var ties = 0
        for match in input.matches {
            switch match.outcome {
            case .win: wins += 1
            case .loss: losses += 1
            case .tie: ties += 1
            }
        }
        let value = estimatedValue(ownerships: input.ownerships, pricing: input.pricing)
        return ProfileDashboard(
            deckCount: input.decks.count,
            wins: wins,
            losses: losses,
            ties: ties,
            ownedPrintings: input.ownedPrintings,
            totalPrintings: input.totalPrintings,
            missingCopies: missingCopies(
                decks: input.decks,
                ownedCopiesByDeckLimitID: input.ownedCopiesByDeckLimitID
            ),
            watchlistCount: input.watchlistCount,
            watchlistBelowThreshold: input.watchlistBelowThreshold,
            nextEvent: input.events
                .filter { $0.startsAt > input.now }
                .min { $0.startsAt < $1.startsAt },
            estimatedValueEUR: value.totalEUR,
            pricedOwnedCopies: value.pricedCopies,
            totalOwnedCopies: value.totalCopies
        )
    }

    static func missingCopies(
        decks: [Deck],
        ownedCopiesByDeckLimitID: [String: Int]
    ) -> Int {
        var requiredByDeckLimitID: [String: Int] = [:]
        for deck in decks {
            var requiredInDeck: [String: Int] = [:]
            for card in deck.cards {
                requiredInDeck[card.deckLimitID, default: 0] += max(0, card.quantity)
            }
            for (deckLimitID, quantity) in requiredInDeck {
                requiredByDeckLimitID[deckLimitID] = max(
                    requiredByDeckLimitID[deckLimitID] ?? 0, quantity
                )
            }
        }
        return requiredByDeckLimitID.reduce(0) { total, entry in
            total + max(0, entry.value - max(0, ownedCopiesByDeckLimitID[entry.key] ?? 0))
        }
    }

    struct EstimatedValue: Sendable, Hashable {
        var totalEUR: Double
        var pricedCopies: Int
        var totalCopies: Int
    }

    static func estimatedValue(
        ownerships: [CardOwnership],
        pricing: [CardPricing]
    ) -> EstimatedValue {
        let priceByVariantID = Dictionary(
            pricing.compactMap { snapshot -> (String, Double)? in
                guard let price = cardmarketPriceEUR(snapshot) else { return nil }
                return (snapshot.variantID, price)
            },
            uniquingKeysWith: { first, _ in first }
        )
        var totalEUR = 0.0
        var pricedCopies = 0
        var totalCopies = 0
        for ownership in ownerships where ownership.copiesCount > 0 {
            totalCopies += ownership.copiesCount
            if let price = priceByVariantID[ownership.variantID] {
                totalEUR += price * Double(ownership.copiesCount)
                pricedCopies += ownership.copiesCount
            }
        }
        return EstimatedValue(
            totalEUR: totalEUR, pricedCopies: pricedCopies, totalCopies: totalCopies
        )
    }

    /// Cached Cardmarket EUR figure, trend first so one cheap listing
    /// does not distort the estimate. Never converts other currencies.
    static func cardmarketPriceEUR(_ pricing: CardPricing) -> Double? {
        pricing.entries
            .filter { $0.market == .cardmarket && $0.currencyCode == "EUR" }
            .compactMap { $0.trend ?? $0.average ?? $0.low }
            .filter { $0.isFinite && $0 >= 0 }
            .first
    }
}
