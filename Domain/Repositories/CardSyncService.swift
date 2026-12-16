import Foundation
import PokeTrainerLabDomain

/// Boundary protocol between Features and the concrete sync engine in
/// `PokeTrainerLabData`. Features depend on this summary-shaped interface;
/// the adapter in `App/` maps the data-layer result onto it.
struct CardSyncFailureSummary: Sendable, Hashable {
    let stage: String
    let language: CardLanguage
    let setCode: String?
    let message: String
}

struct CardSyncSummary: Sendable, Hashable {
    let setsUpserted: Int
    let setsSkipped: Int
    let cardsUpserted: Int
    let cardsSkipped: Int
    let failures: [CardSyncFailureSummary]
    /// Expected vs obtained coverage per scope/set/language, including the
    /// aggregated detail failures behind every gap.
    let coverage: [SyncCoverage]

    var hasFailures: Bool { !failures.isEmpty }
    var detailFailures: [SyncDetailFailure] { coverage.flatMap(\.failures) }
    var partialCoverage: [SyncCoverage] { coverage.filter(\.isPartial) }
    var isPartial: Bool { hasFailures || !partialCoverage.isEmpty }
    /// False when a required scope fell below its completeness threshold:
    /// callers must not checkpoint that scope as fully synced.
    var isComplete: Bool { !hasFailures && !coverage.contains(where: \.isBlockingPartial) }
}

protocol CardSyncService: Sendable {
    func syncMetadata(languages: [CardLanguage]) async -> CardSyncSummary
    func syncCards(setCode: String, language: CardLanguage) async -> CardSyncSummary
}

/// Boundary for reading a user-picked collection CSV file. The concrete
/// loader (security-scoped resource handling, size limits, encodings) lives
/// in the data layer; Features only see the parsed domain value.
protocol CollectionImportFileLoading: Sendable {
    func load(_ url: URL) throws -> ParsedCollectionImport
}
