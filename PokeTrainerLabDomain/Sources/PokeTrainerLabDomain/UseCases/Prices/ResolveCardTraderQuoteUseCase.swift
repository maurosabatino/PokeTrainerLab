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

    public init(provider: any CardTraderProvider, mappings: any CardTraderMappingStoring) {
        self.provider = provider
        self.mappings = mappings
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

        let expansions = try await provider.expansions(token: token)
        let candidates = matcher.candidateExpansions(for: reference, expansions: expansions)
        var blueprints: [CardTraderBlueprint] = []
        for candidate in candidates {
            try Task.checkCancellation()
            blueprints += try await provider.blueprints(expansionID: candidate.id, token: token)
        }
        try Task.checkCancellation()
        switch matcher.execute(reference: reference, expansions: candidates, blueprints: blueprints) {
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
