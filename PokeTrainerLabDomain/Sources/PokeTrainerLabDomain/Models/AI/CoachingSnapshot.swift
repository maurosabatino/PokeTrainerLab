import Foundation

/// Aggregated, anonymized local data that may leave the device for one
/// coaching request, after the user previews the exact payload and
/// consents. Built only from numbers the app already computes:
///
/// - no deck or variant names, notes, opponent names, dates, or raw
///   battle logs (variants are "Variant 1", "Variant 2", ...);
/// - opponent and meta archetype names are public metagame labels;
/// - card identity appears only as `deckLimitID` + quantity deltas
///   between variants, which is the minimum a list suggestion needs.
public struct CoachingSnapshot: Sendable, Equatable {
    public let formatName: String
    public let overallRecord: MatchStatistics
    public let goingFirstRecord: MatchStatistics
    public let goingSecondRecord: MatchStatistics
    public let variants: [VariantSummary]
    public let matchups: [MatchupSummary]
    public let consistency: ConsistencySummary?
    public let meta: [MetaSummary]
    /// Players/events behind `meta`; zero when meta was not included.
    public let metaPlayers: Int
    public let metaEvents: Int

    public init(
        formatName: String, overallRecord: MatchStatistics,
        goingFirstRecord: MatchStatistics, goingSecondRecord: MatchStatistics,
        variants: [VariantSummary], matchups: [MatchupSummary],
        consistency: ConsistencySummary?, meta: [MetaSummary],
        metaPlayers: Int, metaEvents: Int
    ) {
        self.formatName = formatName
        self.overallRecord = overallRecord
        self.goingFirstRecord = goingFirstRecord
        self.goingSecondRecord = goingSecondRecord
        self.variants = variants
        self.matchups = matchups
        self.consistency = consistency
        self.meta = meta
        self.metaPlayers = metaPlayers
        self.metaEvents = metaEvents
    }

    public struct VariantSummary: Sendable, Equatable {
        /// Anonymized label ("Variant 1"), never the user's variant name.
        public let label: String
        public let isCurrent: Bool
        public let record: MatchStatistics
        /// Card changes vs the parent variant, when one exists.
        public let changesFromParent: [DeckVariantDiffEntry]

        public init(
            label: String, isCurrent: Bool, record: MatchStatistics,
            changesFromParent: [DeckVariantDiffEntry]
        ) {
            self.label = label
            self.isCurrent = isCurrent
            self.record = record
            self.changesFromParent = changesFromParent
        }
    }

    public struct MatchupSummary: Sendable, Equatable {
        public let opponentArchetype: String
        /// The user's own subjective assessment, when recorded.
        public let assessment: MatchupAssessment?
        public let record: MatchStatistics

        public init(
            opponentArchetype: String, assessment: MatchupAssessment?,
            record: MatchStatistics
        ) {
            self.opponentArchetype = opponentArchetype
            self.assessment = assessment
            self.record = record
        }
    }

    /// Consistency aggregates with denominators, mirroring
    /// `ConsistencyAnalytics` without any per-match detail.
    public struct ConsistencySummary: Sendable, Equatable {
        public let analyzedMatches: Int
        public let excludedMatches: Int
        public let mulliganRate: RateMetric
        public let averageMulligans: AverageMetric
        public let benchSetupRate: RateMetric
        public let loneActiveRate: RateMetric
        public let firstPrizeRate: RateMetric
        public let averageFirstPrizeTurn: AverageMetric
        public let averagePrizesTaken: AverageMetric
        public let averagePrizesConceded: AverageMetric
        public let openingActive: [OpeningActiveStatistics]

        public init(analytics: ConsistencyAnalytics) {
            analyzedMatches = analytics.analyzedMatches
            excludedMatches = analytics.excludedMatches
            mulliganRate = analytics.mulliganRate
            averageMulligans = analytics.averageMulligans
            benchSetupRate = analytics.benchSetupRate
            loneActiveRate = analytics.loneActiveRate
            firstPrizeRate = analytics.firstPrizeRate
            averageFirstPrizeTurn = analytics.averageFirstPrizeTurn
            averagePrizesTaken = analytics.averagePrizesTaken
            averagePrizesConceded = analytics.averagePrizesConceded
            openingActive = analytics.openingActive
        }
    }

    public struct MetaSummary: Sendable, Equatable {
        public let archetype: String
        public let players: Int
        /// Share of sampled players in [0, 1].
        public let share: Double
        public let record: MatchStatistics

        public init(archetype: String, players: Int, share: Double, record: MatchStatistics) {
            self.archetype = archetype
            self.players = players
            self.share = share
            self.record = record
        }
    }
}

/// Typed input for `BuildCoachingSnapshotUseCase`: everything is already
/// loaded/computed by the feature; the use case only aggregates and
/// anonymizes, so it stays deterministic and testable.
public struct CoachingSnapshotInput: Sendable {
    public let format: DeckFormat
    public let matches: [MatchRecord]
    public let variants: [DeckVariant]
    public let matchupAssessments: [MatchupEntry]
    public let consistency: ConsistencyAnalytics?
    public let meta: MetagameSnapshot?

    public init(
        format: DeckFormat, matches: [MatchRecord], variants: [DeckVariant],
        matchupAssessments: [MatchupEntry], consistency: ConsistencyAnalytics?,
        meta: MetagameSnapshot?
    ) {
        self.format = format
        self.matches = matches
        self.variants = variants
        self.matchupAssessments = matchupAssessments
        self.consistency = consistency
        self.meta = meta
    }
}
