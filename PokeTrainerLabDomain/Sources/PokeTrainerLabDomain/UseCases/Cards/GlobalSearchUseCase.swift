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
///
/// Repeated queries (one per keystroke) should reuse an `Index`: deck and
/// event names are folded once at build time and species reuse their
/// already-folded `foldedSearchableNames`, so a query never re-normalizes
/// a name. Results are capped per section (`limitPerSection`).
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

    /// Pre-folded searchable fields per section. Build once when the
    /// catalog loads (off the main actor), then query per keystroke.
    public struct Index: Sendable {
        struct DeckEntry: Sendable {
            let deck: Deck
            let foldedFields: [String]
        }

        struct SpeciesEntry: Sendable {
            let species: PokedexSpecies
            let foldedFields: [String]
        }

        struct EventEntry: Sendable {
            let event: PersonalEvent
            let foldedFields: [String]
        }

        let decks: [DeckEntry]
        let species: [SpeciesEntry]
        let events: [EventEntry]

        public init(decks: [Deck], species: [PokedexSpecies], events: [PersonalEvent]) {
            self.decks = decks.map { deck in
                DeckEntry(deck: deck, foldedFields: [deck.name.normalizedForSearch])
            }
            self.species = species.map { entry in
                SpeciesEntry(
                    species: entry,
                    foldedFields: entry.foldedSearchableNames + [String(entry.dexID)]
                )
            }
            self.events = events.map { event in
                EventEntry(
                    event: event,
                    foldedFields: [
                        event.title.normalizedForSearch,
                        (event.location ?? "").normalizedForSearch
                    ]
                )
            }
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

    /// One-shot convenience; folds every name on each call, so keystroke
    /// paths must use `execute(index:query:limitPerSection:)` instead.
    public func execute(_ input: Input) -> Results {
        execute(
            index: Index(decks: input.decks, species: input.species, events: input.events),
            query: input.query,
            limitPerSection: input.limitPerSection
        )
    }

    public func execute(index: Index, query: String, limitPerSection: Int = 5) -> Results {
        let foldedQuery = query.normalizedForSearch
        guard foldedQuery.count >= 2 else { return .empty }
        let limit = max(0, limitPerSection)
        let decks = Array(rankedDecks(index.decks, query: foldedQuery).prefix(limit))
        // A superseded keystroke abandons the remaining sections; the
        // caller discards cancelled output instead of publishing it.
        guard !Task.isCancelled else { return .empty }
        let species = Array(rankedSpecies(index.species, query: foldedQuery).prefix(limit))
        guard !Task.isCancelled else { return .empty }
        let events = Array(rankedEvents(index.events, query: foldedQuery).prefix(limit))
        return Results(decks: decks, species: species, events: events)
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

    /// `foldedFields` must already be normalized (see `Index`); only the
    /// query is folded, once per search.
    private func score(foldedFields: [String], query: String) -> (rank: Int, sortKey: String)? {
        let ranks = foldedFields.compactMap { field -> Int? in
            if field == query { return 0 }
            if field.hasPrefix(query) { return 1 }
            if field.contains(query) { return 2 }
            return nil
        }
        guard let best = ranks.min() else { return nil }
        return (best, foldedFields.first ?? "")
    }

    private func rankedDecks(_ entries: [Index.DeckEntry], query: String) -> [Deck] {
        entries.enumerated().compactMap { index, entry -> Scored? in
            score(foldedFields: entry.foldedFields, query: query).map {
                Scored(index: index, rank: $0.rank, sortKey: $0.sortKey)
            }
        }.sorted().map { entries[$0.index].deck }
    }

    private func rankedSpecies(_ entries: [Index.SpeciesEntry], query: String) -> [PokedexSpecies] {
        entries.enumerated().compactMap { index, entry -> Scored? in
            score(foldedFields: entry.foldedFields, query: query).map {
                Scored(index: index, rank: $0.rank, sortKey: $0.sortKey)
            }
        }.sorted().map { entries[$0.index].species }
    }

    private func rankedEvents(_ entries: [Index.EventEntry], query: String) -> [PersonalEvent] {
        entries.enumerated().compactMap { index, entry -> Scored? in
            score(foldedFields: entry.foldedFields, query: query).map {
                Scored(index: index, rank: $0.rank, sortKey: $0.sortKey)
            }
        }.sorted().map { entries[$0.index].event }
    }
}
