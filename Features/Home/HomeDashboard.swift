import Foundation
import PokeTrainerLabDomain

/// Time-of-day bucket behind the Home greeting. Pure value so the
/// boundaries are unit-testable without a clock.
enum HomeGreetingPeriod: Sendable, Hashable {
    case morning
    case afternoon
    case evening
    case night

    init(hour: Int) {
        switch hour {
        case 5 ..< 12: self = .morning
        case 12 ..< 18: self = .afternoon
        case 18 ..< 23: self = .evening
        default: self = .night
        }
    }

    init(date: Date, calendar: Calendar = .current) {
        self.init(hour: calendar.component(.hour, from: date))
    }
}

/// One point of the recent-matches trend: cumulative score rate
/// (win = 1, tie = 0.5, loss = 0) up to and including that match,
/// oldest first. Derived only from recorded matches.
struct HomeMatchTrendPoint: Identifiable, Sendable, Hashable {
    let index: Int
    let scoreRate: Double
    let outcome: MatchOutcome

    var id: Int { index }
}

/// Missing copies of the active deck, aggregated from real gaps.
struct HomeMissingSummary: Sendable, Hashable {
    let copies: Int
    let distinctCards: Int

    static let none = HomeMissingSummary(copies: 0, distinctCards: 0)
}

/// Everything the Home B dashboard shows beyond the catalog/deck data
/// `HomeViewModel` already loads. Every field comes from an existing
/// repository; empty collections mean "nothing recorded", never filler.
struct HomeDashboardSummary: Sendable {
    let upcomingEvents: [PersonalEvent]
    let recentMatches: [MatchRecord]
    let trendPoints: [HomeMatchTrendPoint]
    let recentStatistics: MatchStatistics
    let watchAlerts: [PriceWatchAlert]
    let watchlistCount: Int
    /// True only when every watched card could be compared against a
    /// cached price. When false the UI must not claim "no alerts".
    let watchlistChecked: Bool

    static let empty = HomeDashboardSummary(
        upcomingEvents: [], recentMatches: [], trendPoints: [],
        recentStatistics: .empty, watchAlerts: [],
        watchlistCount: 0, watchlistChecked: false
    )
}

/// Typed input for `HomeDashboardBuilder`, loaded by the view model
/// from the existing calendar, match and price-watch repositories.
struct HomeDashboardInput: Sendable {
    var events: [PersonalEvent]
    var matches: [MatchRecord]
    var watchAlerts: [PriceWatchAlert]
    var watchlistCount: Int
    var watchlistChecked: Bool
    var now: Date
}

/// Pure aggregation for Home B. Deterministic and testable: upcoming
/// events are future-only and soonest first, recent matches are newest
/// first, and the trend covers at most the last ten recorded matches.
enum HomeDashboardBuilder {
    static let upcomingLimit = 8
    static let recentMatchLimit = 5
    static let trendMatchLimit = 10

    static func build(_ input: HomeDashboardInput) -> HomeDashboardSummary {
        let sortedMatches = input.matches.sorted(by: newestFirst)
        let trendMatches = Array(sortedMatches.prefix(trendMatchLimit).reversed())
        return HomeDashboardSummary(
            upcomingEvents: upcomingEvents(events: input.events, now: input.now),
            recentMatches: Array(sortedMatches.prefix(recentMatchLimit)),
            trendPoints: trendPoints(matches: trendMatches),
            recentStatistics: ComputeMatchStatisticsUseCase()
                .overall(matches: trendMatches),
            watchAlerts: input.watchAlerts,
            watchlistCount: input.watchlistCount,
            watchlistChecked: input.watchlistChecked
        )
    }

    static func upcomingEvents(events: [PersonalEvent], now: Date) -> [PersonalEvent] {
        Array(
            events
                .filter { $0.startsAt > now }
                .sorted { ($0.startsAt, $0.id.uuidString) < ($1.startsAt, $1.id.uuidString) }
                .prefix(upcomingLimit)
        )
    }

    /// Cumulative score rate over `matches` in chronological order.
    static func trendPoints(matches: [MatchRecord]) -> [HomeMatchTrendPoint] {
        var score = 0.0
        return matches.enumerated().map { offset, match in
            score += match.outcome.scoreContribution
            return HomeMatchTrendPoint(
                index: offset + 1,
                scoreRate: score / Double(offset + 1),
                outcome: match.outcome
            )
        }
    }

    static func missingSummary(gaps: [CardGap]) -> HomeMissingSummary {
        let missing = gaps.filter { $0.missing > 0 }
        return HomeMissingSummary(
            copies: missing.reduce(0) { $0 + $1.missing },
            distinctCards: missing.count
        )
    }

    /// The deck's main card for the hero artwork: a Pokémon first, then
    /// a printing that actually has artwork, then the highest quantity
    /// in the deck; ties keep deck order. `nil` when no deck card
    /// resolves against the loaded catalog.
    static func mainCard(
        deck: Deck,
        cardsByVariantID: [String: PokemonCard]
    ) -> PokemonCard? {
        let candidates = deck.cards.enumerated().compactMap { offset, deckCard in
            cardsByVariantID[deckCard.variantID].map { card in
                MainCardCandidate(
                    card: card,
                    isPokemon: deckCard.section == .pokemon,
                    hasArtwork: card.images.front != nil,
                    matchesDeckName: DeckArtworkNameMatch.matches(card.name, in: deck.name),
                    quantity: deckCard.quantity,
                    offset: offset
                )
            }
        }
        return candidates.max(by: isWeakerMainCard)?.card
    }

    private struct MainCardCandidate {
        let card: PokemonCard
        let isPokemon: Bool
        let hasArtwork: Bool
        let matchesDeckName: Bool
        let quantity: Int
        let offset: Int
    }

    private static func isWeakerMainCard(
        _ lhs: MainCardCandidate,
        _ rhs: MainCardCandidate
    ) -> Bool {
        if lhs.isPokemon != rhs.isPokemon { return !lhs.isPokemon }
        if lhs.hasArtwork != rhs.hasArtwork { return !lhs.hasArtwork }
        if lhs.matchesDeckName != rhs.matchesDeckName { return !lhs.matchesDeckName }
        if lhs.quantity != rhs.quantity { return lhs.quantity < rhs.quantity }
        return lhs.offset > rhs.offset
    }

    private static func newestFirst(_ lhs: MatchRecord, _ rhs: MatchRecord) -> Bool {
        if lhs.playedAt != rhs.playedAt { return lhs.playedAt > rhs.playedAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
