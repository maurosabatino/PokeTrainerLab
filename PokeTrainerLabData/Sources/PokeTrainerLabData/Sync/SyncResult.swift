import Foundation
import PokeTrainerLabDomain

/// Outcome of one sync entry point. `coverage` carries expected vs obtained
/// counts per scope/set/language with aggregated detail failures;
/// `failures` carries stage-level failures, including one aggregated entry
/// per required coverage scope that fell below the completeness threshold,
/// so existing `hasFailures` callers never checkpoint a partial set.
public struct SyncResult: Sendable, Hashable {
    public let provider: CardSourceProvider
    public let languages: [CardLanguage]
    public let seriesUpserted: Int
    public let seriesSkipped: Int
    public let setsUpserted: Int
    public let setsSkipped: Int
    public let cardsUpserted: Int
    public let cardsSkipped: Int
    public let failures: [SyncFailure]
    public let coverage: [SyncCoverage]

    public init(
        provider: CardSourceProvider,
        languages: [CardLanguage] = [],
        seriesUpserted: Int = 0,
        seriesSkipped: Int = 0,
        setsUpserted: Int = 0,
        setsSkipped: Int = 0,
        cardsUpserted: Int = 0,
        cardsSkipped: Int = 0,
        failures: [SyncFailure] = [],
        coverage: [SyncCoverage] = []
    ) {
        self.provider = provider
        self.languages = languages
        self.seriesUpserted = seriesUpserted
        self.seriesSkipped = seriesSkipped
        self.setsUpserted = setsUpserted
        self.setsSkipped = setsSkipped
        self.cardsUpserted = cardsUpserted
        self.cardsSkipped = cardsSkipped
        self.failures = failures
        self.coverage = coverage
    }

    public var hasFailures: Bool { !failures.isEmpty }

    /// Every aggregated detail failure behind the coverage gaps.
    public var detailFailures: [SyncDetailFailure] { coverage.flatMap(\.failures) }

    /// Some expected data is missing (including best-effort scopes such as
    /// missing translations or pricing), or a stage failed outright.
    public var isPartial: Bool { hasFailures || coverage.contains(where: \.isPartial) }

    /// Safe to treat as fully synced / checkpoint as complete: no stage
    /// failures and every required coverage scope reached its threshold.
    public var isComplete: Bool { !hasFailures && !coverage.contains(where: \.isBlockingPartial) }
}

public struct SyncFailure: Sendable, Hashable {
    public enum Stage: String, Sendable {
        case series
        case sets
        case cards
    }
    public let stage: Stage
    public let language: CardLanguage
    public let setCode: String?
    public let message: String

    public init(stage: Stage, language: CardLanguage, setCode: String?, message: String) {
        self.stage = stage
        self.language = language
        self.setCode = setCode
        self.message = message
    }
}
