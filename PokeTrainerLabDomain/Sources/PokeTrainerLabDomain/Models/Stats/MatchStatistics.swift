import Foundation

/// Win/loss/tie counters with derived ratios. Returned by statistics use cases
/// at multiple granularities (per deck, per archetype, per event).
public struct MatchStatistics: Sendable, Hashable, Codable {
    public let wins: Int
    public let losses: Int
    public let ties: Int

    public init(wins: Int = 0, losses: Int = 0, ties: Int = 0) {
        self.wins = wins
        self.losses = losses
        self.ties = ties
    }

    public var totalMatches: Int { wins + losses + ties }

    /// Wins + 0.5 × ties, divided by total matches. Standard TCG event scoring.
    public var winRate: Double {
        guard totalMatches > 0 else { return 0 }
        let weighted = Double(wins) + 0.5 * Double(ties)
        return weighted / Double(totalMatches)
    }

    public var lossRate: Double {
        guard totalMatches > 0 else { return 0 }
        return Double(losses) / Double(totalMatches)
    }

    public static let empty = MatchStatistics()
}

/// Stats sliced by a particular dimension (deck / archetype / event / format).
public struct GroupedMatchStatistics<Key: Sendable & Hashable & Codable>: Sendable, Hashable, Codable {
    public let entries: [Key: MatchStatistics]

    public init(entries: [Key: MatchStatistics]) {
        self.entries = entries
    }

    /// Convenience: returns the aggregate stats across all groups.
    public var overall: MatchStatistics {
        entries.values.reduce(MatchStatistics()) { acc, stats in
            MatchStatistics(
                wins: acc.wins + stats.wins,
                losses: acc.losses + stats.losses,
                ties: acc.ties + stats.ties
            )
        }
    }
}
