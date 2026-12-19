import Foundation

/// Aggregates match records into win/loss/tie stats and slices them across
/// deck, archetype, event and format dimensions. Pure logic — no repository
/// dependency because the orchestrating layer typically already holds the
/// match list (loaded by the UI for display).
public struct ComputeMatchStatisticsUseCase: Sendable {
    public init() {}

    public func overall(matches: [MatchRecord]) -> MatchStatistics {
        aggregate(matches: matches)
    }

    public func byDeck(matches: [MatchRecord]) -> GroupedMatchStatistics<Deck.ID> {
        var buckets: [Deck.ID: [MatchRecord]] = [:]
        for match in matches {
            guard let deckID = match.deckID else { continue }
            buckets[deckID, default: []].append(match)
        }
        let entries = buckets.mapValues(aggregate(matches:))
        return GroupedMatchStatistics(entries: entries)
    }

    /// Per-variant statistics: the primary granularity. Matches without a
    /// variant link (legacy, not yet migrated) are excluded here but still
    /// count in deck and overall aggregates.
    public func byVariant(matches: [MatchRecord]) -> GroupedMatchStatistics<DeckVariant.ID> {
        var buckets: [DeckVariant.ID: [MatchRecord]] = [:]
        for match in matches {
            guard let variantID = match.deckVariantID else { continue }
            buckets[variantID, default: []].append(match)
        }
        return GroupedMatchStatistics(entries: buckets.mapValues(aggregate(matches:)))
    }

    public func firstSecondSplit(matches: [MatchRecord]) -> FirstSecondStatistics {
        FirstSecondStatistics(
            goingFirst: aggregate(matches: matches.filter { $0.wentFirst == true }),
            goingSecond: aggregate(matches: matches.filter { $0.wentFirst == false }),
            unknownCount: matches.filter { $0.wentFirst == nil }.count
        )
    }

    public func byOpponentArchetype(matches: [MatchRecord]) -> GroupedMatchStatistics<DeckArchetype> {
        let grouped = Dictionary(grouping: matches) { $0.opponentArchetype.normalized }
        var entries: [DeckArchetype: MatchStatistics] = [:]
        for group in grouped.values {
            guard let representative = group.first else { continue }
            entries[representative.opponentArchetype] = aggregate(matches: group)
        }
        return GroupedMatchStatistics(entries: entries)
    }

    public func byEvent(matches: [MatchRecord]) -> GroupedMatchStatistics<String> {
        let withEvent = matches.compactMap { match -> (name: String, match: MatchRecord)? in
            guard let event = match.event?.trimmingCharacters(in: .whitespacesAndNewlines), !event.isEmpty else { return nil }
            return (event, match)
        }
        let grouped = Dictionary(grouping: withEvent) { $0.name.normalizedForSearch }
        var entries: [String: MatchStatistics] = [:]
        for group in grouped.values {
            guard let representative = group.first else { continue }
            entries[representative.name] = aggregate(matches: group.map(\.match))
        }
        return GroupedMatchStatistics(entries: entries)
    }

    public func byFormat(matches: [MatchRecord]) -> GroupedMatchStatistics<DeckFormat> {
        var buckets: [DeckFormat: [MatchRecord]] = [:]
        for match in matches {
            buckets[match.format, default: []].append(match)
        }
        let entries = buckets.mapValues(aggregate(matches:))
        return GroupedMatchStatistics(entries: entries)
    }

    // MARK: - Helpers

    private func aggregate(matches: [MatchRecord]) -> MatchStatistics {
        var wins = 0
        var losses = 0
        var ties = 0
        for match in matches {
            switch match.outcome {
            case .win: wins += 1
            case .loss: losses += 1
            case .tie: ties += 1
            }
        }
        return MatchStatistics(wins: wins, losses: losses, ties: ties)
    }
}
