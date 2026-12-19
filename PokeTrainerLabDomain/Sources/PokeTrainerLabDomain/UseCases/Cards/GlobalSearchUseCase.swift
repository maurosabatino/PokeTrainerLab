import Foundation

/// Unified local search across decks, Pokédex species and personal
/// tournament/league events. Cards and expansions keep their existing
/// dedicated filters in Search; this use case covers the other sections
/// with the same normalized matching and deterministic ranking
/// (exact, then prefix, then substring; ties alphabetical).
///
/// Limitless tournaments are deliberately not searched here: they are
/// remote data and a keystroke must not trigger network fetches. The
/// tournaments section in Search shows the player's own events.
public struct GlobalSearchUseCase: Sendable {
    public struct Input: Sendable {
        public let query: String
        public let decks: [Deck]
        public let species: [PokedexSpecies]
        public let events: [PersonalEvent]
        public let limitPerSection: Int

        public init(
            query: String, decks: [Deck], species: [PokedexSpecies],
            events: [PersonalEvent], limitPerSection: Int = 5
        ) {
            self.query = query
            self.decks = decks
            self.species = species
            self.events = events
            self.limitPerSection = limitPerSection
        }
    }

    public struct Results: Sendable, Equatable {
        public let decks: [Deck]
        public let species: [PokedexSpecies]
        public let events: [PersonalEvent]

        public var isEmpty: Bool { decks.isEmpty && species.isEmpty && events.isEmpty }

        public static let empty = Results(decks: [], species: [], events: [])
    }

    public init() {}

    public func execute(_ input: Input) -> Results {
        let query = input.query.normalizedForSearch
        guard query.count >= 2 else { return .empty }
        let limit = max(0, input.limitPerSection)
        return Results(
            decks: Array(rankedDecks(input.decks, query: query).prefix(limit)),
            species: Array(rankedSpecies(input.species, query: query).prefix(limit)),
            events: Array(rankedEvents(input.events, query: query).prefix(limit))
        )
    }

    /// Typed scoring row (no closure-parameterized logic): position in the
    /// source array plus match rank and deterministic sort key.
    private struct Scored: Comparable {
        let index: Int
        let rank: Int
        let sortKey: String

        static func < (lhs: Scored, rhs: Scored) -> Bool {
            (lhs.rank, lhs.sortKey, lhs.index) < (rhs.rank, rhs.sortKey, rhs.index)
        }
    }

    private func score(fields: [String], query: String) -> (rank: Int, sortKey: String)? {
        let normalizedFields = fields.map(\.normalizedForSearch)
        let ranks = normalizedFields.compactMap { field -> Int? in
            if field == query { return 0 }
            if field.hasPrefix(query) { return 1 }
            if field.contains(query) { return 2 }
            return nil
        }
        guard let best = ranks.min() else { return nil }
        return (best, normalizedFields.first ?? "")
    }

    private func rankedDecks(_ decks: [Deck], query: String) -> [Deck] {
        decks.enumerated().compactMap { index, deck -> Scored? in
            score(fields: [deck.name], query: query).map {
                Scored(index: index, rank: $0.rank, sortKey: $0.sortKey)
            }
        }.sorted().map { decks[$0.index] }
    }

    private func rankedSpecies(_ species: [PokedexSpecies], query: String) -> [PokedexSpecies] {
        species.enumerated().compactMap { index, entry -> Scored? in
            score(fields: entry.foldedSearchableNames + [String(entry.dexID)], query: query).map {
                Scored(index: index, rank: $0.rank, sortKey: $0.sortKey)
            }
        }.sorted().map { species[$0.index] }
    }

    private func rankedEvents(_ events: [PersonalEvent], query: String) -> [PersonalEvent] {
        events.enumerated().compactMap { index, event -> Scored? in
            score(fields: [event.title, event.location ?? ""], query: query).map {
                Scored(index: index, rank: $0.rank, sortKey: $0.sortKey)
            }
        }.sorted().map { events[$0.index] }
    }
}
