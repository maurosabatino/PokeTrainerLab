import Foundation

public enum CardTraderQuoteResolution: Sendable, Equatable {
    case quoted(CardTraderQuote)
    case needsConfirmation([CardTraderMappingCandidate])
    case notFound
}

public struct ResolveCardTraderQuoteUseCase: Sendable {
    private let provider: any CardTraderProvider
    private let mappings: any CardTraderMappingStoring
    private let matcher = MatchCardTraderBlueprintUseCase()
    private let identityProvider: (any CardTraderIdentityProviding)?

    public init(provider: any CardTraderProvider, mappings: any CardTraderMappingStoring,
                identityProvider: (any CardTraderIdentityProviding)? = nil) {
        self.provider = provider
        self.mappings = mappings
        self.identityProvider = identityProvider
    }

    public func execute(
        reference: CardTraderCardReference,
        preferences: CardTraderPreferences,
        token: String,
        forceRefresh: Bool
    ) async throws -> CardTraderQuoteResolution {
        guard preferences.isEnabled, !token.isEmpty else { throw CardTraderError.notConfigured }
        if let mapping = mappings.mapping(forVariantID: reference.variantID) {
            return try await quote(mapping.blueprintID, preferences: preferences, token: token, forceRefresh: forceRefresh)
        }

        // The metadata lookup is only for an unresolved, explicitly requested
        // quote. No catalog queries while scrolling and no token leaves CT.
        let evidence: CardTraderMappingEvidence?
        do {
            let value = try await identityProvider?.cardTraderEvidence(for: reference)
            evidence = value.flatMap { $0.matches(reference) ? $0 : nil }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            evidence = nil
        }
        try Task.checkCancellation()
        if let blueprintID = evidence?.blueprintID {
            let result = try await quote(blueprintID, preferences: preferences, token: token, forceRefresh: forceRefresh)
            try Task.checkCancellation()
            saveMapping(variantID: reference.variantID, blueprintID: blueprintID, source: .automatic)
            return result
        }
        let expansions = try await provider.expansions(token: token)
        let candidates = matcher.candidateExpansions(for: reference, expansions: expansions, evidence: evidence)
        var blueprints: [CardTraderBlueprint] = []
        for candidate in candidates {
            try Task.checkCancellation()
            blueprints += try await provider.blueprints(expansionID: candidate.id, token: token)
        }
        try Task.checkCancellation()
        switch matcher.execute(reference: reference, expansions: candidates, blueprints: blueprints, evidence: evidence) {
        case let .automaticByExactProductID(blueprintID):
            let result = try await quote(blueprintID, preferences: preferences, token: token, forceRefresh: forceRefresh)
            try Task.checkCancellation()
            saveMapping(variantID: reference.variantID, blueprintID: blueprintID, source: .automatic)
            return result
        case let .automatic(blueprintID, usedCollectorNumber):
            if usedCollectorNumber {
                saveMapping(variantID: reference.variantID, blueprintID: blueprintID, source: .automatic)
            }
            return try await quote(blueprintID, preferences: preferences, token: token, forceRefresh: forceRefresh)
        case let .ambiguous(candidates):
            return .needsConfirmation(candidates)
        case .notFound:
            return .notFound
        }
    }

    public func confirm(_ candidate: CardTraderMappingCandidate, for reference: CardTraderCardReference) {
        saveMapping(variantID: reference.variantID, blueprintID: candidate.id, source: .userConfirmed)
    }

    private func saveMapping(variantID: String, blueprintID: Int, source: CardTraderMappingSource) {
        mappings.save(.init(variantID: variantID, blueprintID: blueprintID, source: source, confirmedAt: Date()))
    }

    private func quote(
        _ blueprintID: Int, preferences: CardTraderPreferences, token: String, forceRefresh: Bool
    ) async throws -> CardTraderQuoteResolution {
        .quoted(try await provider.quote(.init(
            blueprintID: blueprintID, languageCode: preferences.languageCode, condition: preferences.condition,
            forceRefresh: forceRefresh
        ), token: token))
    }
}
