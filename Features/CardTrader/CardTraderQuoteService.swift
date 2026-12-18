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
    private let matcher = MatchCardTraderBlueprintUseCase()

    var preferences: CardTraderPreferences {
        workspace.preferencesRepository.load()
    }

    var isEnabled: Bool { preferences.isEnabled }

    func outcome(
        for reference: CardTraderCardReference, forceRefresh: Bool = false
    ) async throws -> CardTraderQuoteOutcome {
        let preferences = preferences
        guard preferences.isEnabled else { return .disabled }
        guard let token = try workspace.tokenStore.loadToken() else {
            return .noToken
        }
        let blueprintID: Int
        if let mapping = workspace.mappingStore.mapping(
            forVariantID: reference.variantID
        ) {
            blueprintID = mapping.blueprintID
        } else {
            switch try await resolveMapping(reference: reference, token: token) {
            case .automatic(let resolvedID, _):
                workspace.mappingStore.save(CardTraderMapping(
                    variantID: reference.variantID, blueprintID: resolvedID,
                    source: .automatic, confirmedAt: Date()
                ))
                blueprintID = resolvedID
            case .ambiguous(let candidates):
                return .needsConfirmation(
                    reference: reference, candidates: candidates
                )
            case .notFound:
                return .mappingNotFound
            }
        }
        let quote = try await workspace.provider.quote(
            CardTraderQuoteRequest(
                blueprintID: blueprintID,
                languageCode: preferences.languageCode,
                condition: preferences.condition,
                forceRefresh: forceRefresh
            ),
            token: token
        )
        return .quote(quote)
    }

    /// Persists the user's pick; the next lookup for this card goes
    /// straight to the marketplace.
    func confirmMapping(
        candidate: CardTraderMappingCandidate,
        reference: CardTraderCardReference
    ) {
        workspace.mappingStore.save(CardTraderMapping(
            variantID: reference.variantID,
            blueprintID: candidate.blueprint.id,
            source: .userConfirmed, confirmedAt: Date()
        ))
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

    private func resolveMapping(
        reference: CardTraderCardReference, token: String
    ) async throws -> CardTraderMappingResolution {
        let expansions = try await workspace.provider.expansions(token: token)
        let shortlist = matcher.candidateExpansions(
            for: reference, expansions: expansions
        )
        guard !shortlist.isEmpty else { return .notFound }
        var blueprints: [CardTraderBlueprint] = []
        for expansion in shortlist {
            blueprints += try await workspace.provider.blueprints(
                expansionID: expansion.id, token: token
            )
        }
        return matcher.execute(
            reference: reference, expansions: shortlist, blueprints: blueprints
        )
    }
}
