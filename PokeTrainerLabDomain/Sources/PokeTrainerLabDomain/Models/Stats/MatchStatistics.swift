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

    public var totalMatches: Int { Int.saturatedSum([wins, losses, ties]) }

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

    /// Below this many matches a win rate is indicative, not conclusive.
    /// The UI must say so instead of presenting the percentage as fact.
    public var isSmallSample: Bool { totalMatches < 10 }

    /// Wilson score interval (95%) for the win rate, suited to small
    /// samples. Ties count as half a win, matching `winRate`.
    /// `nil` when there are no matches.
    public var winRateWilsonInterval: WilsonInterval? {
        guard totalMatches > 0 else { return nil }
        let sampleSize = Double(totalMatches)
        let proportion = winRate
        let zScore = 1.96
        let denominator = 1 + zScore * zScore / sampleSize
        let center = (proportion + zScore * zScore / (2 * sampleSize)) / denominator
        let variance = (proportion * (1 - proportion) + zScore * zScore / (4 * sampleSize)) / sampleSize
        let margin = zScore * variance.squareRoot() / denominator
        return WilsonInterval(
            lowerBound: max(0, center - margin),
            upperBound: min(1, center + margin)
        )
    }
}

/// Confidence interval bounds in [0, 1].
public struct WilsonInterval: Sendable, Hashable, Codable {
    public let lowerBound: Double
    public let upperBound: Double

    public init(lowerBound: Double, upperBound: Double) {
        self.lowerBound = lowerBound
        self.upperBound = upperBound
    }
}

/// Statistics split by who went first. Matches without that information
/// are counted in `unknown` and excluded from both splits.
public struct FirstSecondStatistics: Sendable, Hashable, Codable {
    public let goingFirst: MatchStatistics
    public let goingSecond: MatchStatistics
    public let unknownCount: Int

    public init(goingFirst: MatchStatistics, goingSecond: MatchStatistics, unknownCount: Int) {
        self.goingFirst = goingFirst
        self.goingSecond = goingSecond
        self.unknownCount = unknownCount
    }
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
