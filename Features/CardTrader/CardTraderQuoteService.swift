import Foundation
import PokeTrainerLabDomain

/// What one card's CardTrader lookup produced. Mapping ambiguity and
/// "not found" are outcomes, not errors: the UI declares them and, for
/// ambiguity, lets the user confirm a candidate. Nothing is guessed.
enum CardTraderQuoteOutcome: Hashable {
    /// Opt-in off: no request was made.
    case disabled
    /// Opt-in on but no token in the Keychain: no request was made.
    case noToken
    case quote(CardTraderQuote)
    case needsConfirmation(
        reference: CardTraderCardReference,
        candidates: [CardTraderMappingCandidate]
    )
    case mappingNotFound
}

/// One missing-card line for a deck-completion cost request.
struct CardTraderDeckCostRequestLine: Hashable {
    let deckLimitID: String
    let name: String
    let missingCopies: Int
    /// Representative printing to price; nil stays declared unpriced.
    let reference: CardTraderCardReference?
}

struct CardTraderDeckCostOutcome: Hashable {
    let cost: CardTraderDeckCost
    /// Lines waiting on a mapping confirmation (confirm in card detail).
    let ambiguousLineCount: Int
    let mappingNotFoundLineCount: Int
    let failedLineCount: Int
}

/// Orchestrates preferences + Keychain token + mapping + quote for the
/// UI. The token is read from the Keychain per lookup and handed to
/// the provider for the Authorization header only; it is never stored
/// in this service, logged, or included in any outcome.
@MainActor
struct CardTraderQuoteService {
    let workspace: CardTraderWorkspace
    private var resolver: ResolveCardTraderQuoteUseCase {
        ResolveCardTraderQuoteUseCase(provider: workspace.provider, mappings: workspace.mappingStore,
                                      identityProvider: workspace.identityProvider)
    }

    var preferences: CardTraderPreferences {
        workspace.preferencesRepository.load()
    }

    var isEnabled: Bool { preferences.isEnabled }

    func outcome(
        for reference: CardTraderCardReference, forceRefresh: Bool = false,
        marketplacePreferences: MarketplacePreferences? = nil
    ) async throws -> CardTraderQuoteOutcome {
        var preferences = preferences
        // Settings > Prezzi condition/language filters apply here,
        // where support is real: the API takes one `language=` and
        // offers are condition-filtered. The first preferred
        // language wins; no preference keeps the CardTrader
        // section's language. Callers that pass nothing (deck cost)
        // keep the CardTrader preferences as before; card detail and
        // the watchlist pass the user's marketplace preferences.
        if let marketplacePreferences {
            preferences.condition =
                marketplacePreferences.minimumCondition.cardTraderCondition
            if let language = marketplacePreferences.primaryLanguageCode {
                preferences.languageCode = language
            }
        }
        guard preferences.isEnabled else { return .disabled }
        guard let token = try workspace.tokenStore.loadToken() else {
            return .noToken
        }
        switch try await resolver.execute(
            reference: reference, preferences: preferences, token: token, forceRefresh: forceRefresh
        ) {
        case let .quoted(quote): return .quote(quote)
        case let .needsConfirmation(candidates):
            return .needsConfirmation(reference: reference, candidates: candidates)
        case .notFound: return .mappingNotFound
        }
    }

    /// Persists the user's pick; the next lookup for this card goes
    /// straight to the marketplace.
    func confirmMapping(
        candidate: CardTraderMappingCandidate,
        reference: CardTraderCardReference
    ) {
        resolver.confirm(candidate, for: reference)
    }

    /// Sequential by design: the client throttles marketplace calls,
    /// and a deck's missing cards are a bounded, user-started batch.
    func deckCost(
        lines: [CardTraderDeckCostRequestLine]
    ) async -> CardTraderDeckCostOutcome {
        var inputs: [CardTraderDeckCostLineInput] = []
        var ambiguous = 0
        var notFound = 0
        var failed = 0
        for line in lines {
            guard !Task.isCancelled else { break }
            var quote: CardTraderQuote?
            if let reference = line.reference {
                do {
                    switch try await outcome(for: reference) {
                    case .quote(let resolved):
                        quote = resolved
                    case .needsConfirmation:
                        ambiguous += 1
                    case .mappingNotFound:
                        notFound += 1
                    case .disabled, .noToken:
                        failed += 1
                    }
                } catch {
                    guard !Task.isCancelled else { break }
                    workspace.logger.warning(
                        "CardTrader deck cost line failed: \(type(of: error))"
                    )
                    failed += 1
                }
            }
            inputs.append(CardTraderDeckCostLineInput(
                deckLimitID: line.deckLimitID, name: line.name,
                missingCopies: line.missingCopies, quote: quote
            ))
        }
        return CardTraderDeckCostOutcome(
            cost: ComputeCardTraderDeckCostUseCase().execute(lines: inputs),
            ambiguousLineCount: ambiguous,
            mappingNotFoundLineCount: notFound,
            failedLineCount: failed
        )
    }
}
