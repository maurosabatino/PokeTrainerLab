import Foundation
import PokeTrainerLabDomain

/// Abstract upstream provider for series, sets and cards. Implementations are
/// added by extension (one actor per provider), never by editing the protocol —
/// adding a new source must not require changes to existing sources or to consumers.
///
/// The data source operates entirely in terms of Domain types — `Card`-like DTOs
/// are an internal mapper detail and never cross this boundary.
///
/// **Single-language convention**: each call targets one `CardLanguage`. The
/// caller (typically `SyncOrchestrator`) iterates the languages it cares about
/// and gathers the results. This mirrors how the app reasons about cards:
/// a Charizard in IT and a Charizard in EN are two distinct `PokemonCard`s
/// with different `variantID`s and independent ownership counters.
///
/// **Partial results are explicit**: every fetch returns a
/// `SyncFetchOutcome` whose `coverage` reports expected vs obtained counts
/// (per set/language where applicable) and aggregates every detail failure.
/// Implementations must not silently drop a failed series/set/card detail:
/// either the whole fetch throws (no usable list at all, cancellation) or
/// the gap is present in `coverage` with `isPartial == true`.
public protocol CardDataSource: Sendable {
    var providerID: CardSourceProvider { get }

    /// Returns the series catalog for the given language, with coverage for
    /// the per-series detail requests behind it.
    func fetchSeries(language: CardLanguage) async throws -> SyncFetchOutcome<[Series]>

    /// Returns the sets catalog for the given language, with coverage for
    /// the per-set detail requests behind it.
    func fetchSets(language: CardLanguage) async throws -> SyncFetchOutcome<[CardSet]>

    /// Returns all cards in the given set, materialised in the requested language.
    /// Implementations MUST set `CardIdentity.deckLimitID` and `.functionalCardID`
    /// from canonical English data so the same card produces the same identity
    /// regardless of which language is fetched — required for deck-validation
    /// correctness across multi-language collections.
    ///
    /// Coverage must include the canonical `cards` scope for
    /// `(setCode, language)`; missing localised details are reported as a
    /// separate `localizedCards` scope when a fallback card is returned.
    func fetchCards(setCode: String, language: CardLanguage) async throws -> SyncFetchOutcome<[PokemonCard]>
}

public protocol CardPricingDataSource: Sendable {
    func fetchPricing(setCode: String, language: CardLanguage) async throws -> [CardPricing]
}

public enum CardDataSourceError: Error, Sendable, Equatable {
    case invalidEndpoint(String)
    case transport(message: String)
    case httpStatus(code: Int, message: String)
    case malformedResponse(detail: String)
    case unsupportedLanguage(CardLanguage)
    case setNotFound(setCode: String)
}

/// Optional progress capability for user-initiated offline downloads.
public protocol CardDataSourceDownloadProgressReporting: CardDataSource {
    func fetchCards(
        setCode: String, language: CardLanguage,
        onProgress: (@Sendable (_ completed: Int, _ total: Int) -> Void)?
    ) async throws -> SyncFetchOutcome<[PokemonCard]>
}
