import Foundation

/// Builds the descriptive A/B comparison for two variants of one deck.
/// Matches are passed in already filtered per variant by the caller, the
/// same convention as `ComputeMatchStatisticsUseCase`.
public struct CompareDeckVariantsUseCase: Sendable {
    public struct Input: Sendable {
        public let variantA: DeckVariant
        public let matchesA: [MatchRecord]
        public let variantB: DeckVariant
        public let matchesB: [MatchRecord]

        public init(
            variantA: DeckVariant,
            matchesA: [MatchRecord],
            variantB: DeckVariant,
            matchesB: [MatchRecord]
        ) {
            self.variantA = variantA
            self.matchesA = matchesA
            self.variantB = variantB
            self.matchesB = matchesB
        }
    }

    private let statisticsUseCase = ComputeMatchStatisticsUseCase()

    public init() {}

    public func execute(_ input: Input) -> VariantComparison {
        VariantComparison(
            variantA: input.variantA,
            variantB: input.variantB,
            statisticsA: statisticsUseCase.overall(matches: input.matchesA),
            statisticsB: statisticsUseCase.overall(matches: input.matchesB),
            firstSecondA: statisticsUseCase.firstSecondSplit(matches: input.matchesA),
            firstSecondB: statisticsUseCase.firstSecondSplit(matches: input.matchesB),
            diffLines: Self.diffLines(from: input.variantA, to: input.variantB)
        )
    }

    private static func diffLines(
        from variantA: DeckVariant,
        to variantB: DeckVariant
    ) -> [VariantComparisonDiffLine] {
        let quantitiesA = Dictionary(
            variantA.entries.map { ($0.deckLimitID, $0.quantity) },
            uniquingKeysWith: +
        )
        let quantitiesB = Dictionary(
            variantB.entries.map { ($0.deckLimitID, $0.quantity) },
            uniquingKeysWith: +
        )
        return Set(quantitiesA.keys).union(quantitiesB.keys)
            .filter { quantitiesA[$0, default: 0] != quantitiesB[$0, default: 0] }
            .sorted()
            .map {
                VariantComparisonDiffLine(
                    deckLimitID: $0,
                    quantityInA: quantitiesA[$0, default: 0],
                    quantityInB: quantitiesB[$0, default: 0]
                )
            }
    }
}
