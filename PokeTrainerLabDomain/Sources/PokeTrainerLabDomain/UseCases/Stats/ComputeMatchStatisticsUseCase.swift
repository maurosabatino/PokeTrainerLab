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

    public func byOpponentArchetype(matches: [MatchRecord]) -> GroupedMatchStatistics<DeckArchetype> {
        var buckets: [DeckArchetype: [MatchRecord]] = [:]
        for match in matches {
            buckets[match.opponentArchetype, default: []].append(match)
        }
        let entries = buckets.mapValues(aggregate(matches:))
        return GroupedMatchStatistics(entries: entries)
    }

    public func byEvent(matches: [MatchRecord]) -> GroupedMatchStatistics<String> {
        var buckets: [String: [MatchRecord]] = [:]
        for match in matches {
            guard let event = match.event, !event.isEmpty else { continue }
            buckets[event, default: []].append(match)
        }
        let entries = buckets.mapValues(aggregate(matches:))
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
