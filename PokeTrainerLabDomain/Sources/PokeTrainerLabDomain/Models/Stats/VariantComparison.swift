import Foundation

/// One card line where two variant snapshots differ, with the copies each
/// side plays. Keyed by `deckLimitID`, like the snapshots themselves.
public struct VariantComparisonDiffLine: Sendable, Hashable, Codable {
    public let deckLimitID: String
    public let quantityInA: Int
    public let quantityInB: Int

    public init(deckLimitID: String, quantityInA: Int, quantityInB: Int) {
        self.deckLimitID = deckLimitID
        self.quantityInA = quantityInA
        self.quantityInB = quantityInB
    }

    /// Positive when B plays more copies than A.
    public var deltaFromAToB: Int { quantityInB - quantityInA }
}

/// Descriptive A/B comparison of two variants of the same deck.
///
/// This deliberately carries no verdict: with the sample sizes a single
/// player records, a win-rate gap is usually inside the Wilson intervals.
/// The UI shows both records, both intervals, both sample sizes and whether
/// the intervals overlap, and lets the player decide.
public struct VariantComparison: Sendable, Hashable {
    public let variantA: DeckVariant
    public let variantB: DeckVariant
    public let statisticsA: MatchStatistics
    public let statisticsB: MatchStatistics
    public let firstSecondA: FirstSecondStatistics
    public let firstSecondB: FirstSecondStatistics
    /// Only the lines that differ, sorted by `deckLimitID`.
    public let diffLines: [VariantComparisonDiffLine]

    public init(
        variantA: DeckVariant,
        variantB: DeckVariant,
        statisticsA: MatchStatistics,
        statisticsB: MatchStatistics,
        firstSecondA: FirstSecondStatistics,
        firstSecondB: FirstSecondStatistics,
        diffLines: [VariantComparisonDiffLine]
    ) {
        self.variantA = variantA
        self.variantB = variantB
        self.statisticsA = statisticsA
        self.statisticsB = statisticsB
        self.firstSecondA = firstSecondA
        self.firstSecondB = firstSecondB
        self.diffLines = diffLines
    }

    /// Win rate of B minus win rate of A. Descriptive only; see type docs.
    public var winRateDelta: Double { statisticsB.winRate - statisticsA.winRate }

    /// Whether the two 95% Wilson intervals overlap. `nil` when either side
    /// has no matches, so no interval exists to compare.
    public var intervalsOverlap: Bool? {
        guard let intervalA = statisticsA.winRateWilsonInterval,
              let intervalB = statisticsB.winRateWilsonInterval else { return nil }
        return intervalA.lowerBound <= intervalB.upperBound
            && intervalB.lowerBound <= intervalA.upperBound
    }

    /// True when either side is under the small-sample threshold, including
    /// zero matches: percentages must be presented as indicative.
    public var hasSmallSample: Bool {
        statisticsA.isSmallSample || statisticsB.isSmallSample
    }
}
