import Foundation

/// What a coverage entry measures. `cards` is the canonical card list for a
/// set; `localizedCards` is only the localised detail payload on top of it,
/// so a missing translation can be reported without pretending the set
/// itself is missing.
public enum SyncCoverageScope: String, Sendable, Hashable, Codable {
    case series
    case sets
    case cards
    case localizedCards
    case pricing
}

/// Whether falling below the completeness threshold blocks treating the
/// synced scope as complete (and therefore retryable / not checkpointable).
/// Best-effort scopes (missing translations, pricing) are still reported as
/// partial, they just do not block completion on their own.
public enum SyncCoverageRequirement: String, Sendable, Hashable, Codable {
    case required
    case bestEffort
}

/// One aggregated detail failure: a single series/set/card detail request
/// that did not produce usable data. Detail failures are collected and
/// reported to the caller instead of being silently dropped.
public struct SyncDetailFailure: Sendable, Hashable, Codable {
    public enum Kind: String, Sendable, Hashable, Codable {
        /// The upstream resource does not exist (e.g. no translation yet).
        case notFound
        /// Network / HTTP failure: retrying may succeed.
        case transport
        /// Payload arrived but could not be decoded or did not match.
        case malformed
        case unknown
    }

    public let scope: SyncCoverageScope
    public let language: CardLanguage
    public let setCode: String?
    /// Identifier of the item whose detail failed (series id, set code, card id).
    public let itemID: String
    public let kind: Kind
    public let message: String

    public init(
        scope: SyncCoverageScope,
        language: CardLanguage,
        setCode: String? = nil,
        itemID: String,
        kind: Kind,
        message: String
    ) {
        self.scope = scope
        self.language = language
        self.setCode = setCode
        self.itemID = itemID
        self.kind = kind
        self.message = message
    }
}

/// Expected vs obtained counts for one sync scope (per set and language
/// where applicable), plus every detail failure behind the gap.
///
/// `isPartial` means some expected data is missing. `isComplete` means the
/// obtained ratio reaches `completenessThreshold` (100% by default): a set
/// below the threshold must never be treated as fully synced. With a
/// threshold below 1 a scope can be both partial and complete-enough;
/// callers that checkpoint completion must use `isComplete` together with
/// `requirement`, and surface `isPartial` to the user either way.
public struct SyncCoverage: Sendable, Hashable, Codable {
    public static let defaultCompletenessThreshold: Double = 1

    public let scope: SyncCoverageScope
    public let language: CardLanguage
    public let setCode: String?
    public let expectedCount: Int
    public let obtainedCount: Int
    public let failures: [SyncDetailFailure]
    public let completenessThreshold: Double
    public let requirement: SyncCoverageRequirement

    public init(
        scope: SyncCoverageScope,
        language: CardLanguage,
        setCode: String? = nil,
        expectedCount: Int,
        obtainedCount: Int,
        failures: [SyncDetailFailure] = [],
        completenessThreshold: Double = SyncCoverage.defaultCompletenessThreshold,
        requirement: SyncCoverageRequirement = .required
    ) {
        self.scope = scope
        self.language = language
        self.setCode = setCode
        self.expectedCount = max(0, expectedCount)
        self.obtainedCount = max(0, obtainedCount)
        self.failures = failures
        self.completenessThreshold = min(1, max(0, completenessThreshold))
        self.requirement = requirement
    }

    public static func complete(
        scope: SyncCoverageScope,
        language: CardLanguage,
        setCode: String? = nil,
        count: Int,
        requirement: SyncCoverageRequirement = .required
    ) -> SyncCoverage {
        SyncCoverage(
            scope: scope,
            language: language,
            setCode: setCode,
            expectedCount: count,
            obtainedCount: count,
            requirement: requirement
        )
    }

    public var missingCount: Int { max(0, expectedCount - obtainedCount) }

    public var completenessRatio: Double {
        guard expectedCount > 0 else { return failures.isEmpty ? 1 : 0 }
        return min(1, Double(obtainedCount) / Double(expectedCount))
    }

    public var isPartial: Bool { obtainedCount < expectedCount || !failures.isEmpty }

    public var isComplete: Bool { completenessRatio >= completenessThreshold }

    /// Partial in a way that must block completion/checkpointing.
    public var isBlockingPartial: Bool { requirement == .required && !isComplete }

    public func applying(completenessThreshold threshold: Double) -> SyncCoverage {
        SyncCoverage(
            scope: scope,
            language: language,
            setCode: setCode,
            expectedCount: expectedCount,
            obtainedCount: obtainedCount,
            failures: failures,
            completenessThreshold: threshold,
            requirement: requirement
        )
    }
}

/// Value returned by a data-source fetch together with its coverage, so a
/// partial result can never masquerade as a complete one.
public struct SyncFetchOutcome<Value: Sendable>: Sendable {
    public let value: Value
    public let coverage: [SyncCoverage]

    public init(value: Value, coverage: [SyncCoverage] = []) {
        self.value = value
        self.coverage = coverage
    }

    public var detailFailures: [SyncDetailFailure] { coverage.flatMap(\.failures) }

    public var isPartial: Bool { coverage.contains(where: \.isPartial) }

    /// True when every required scope reached its completeness threshold.
    /// Best-effort partial coverage does not block completion.
    public var isComplete: Bool { !coverage.contains(where: \.isBlockingPartial) }
}
