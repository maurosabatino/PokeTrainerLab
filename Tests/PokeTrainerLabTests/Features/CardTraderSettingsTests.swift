import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

private final class FakeTokenStore: CardTraderTokenStoring, @unchecked Sendable {
    var stored: String?
    func loadToken() throws -> String? { stored }
    func saveToken(_ token: String) throws { stored = token }
    func removeToken() throws { stored = nil }
}

private final class FakePreferencesRepository:
    CardTraderPreferencesRepository, @unchecked Sendable {
    private(set) var saved: CardTraderPreferences?
    func load() -> CardTraderPreferences { saved ?? .disabled }
    func save(_ preferences: CardTraderPreferences) { saved = preferences }
}

private final class FakeMappingStore: CardTraderMappingStoring, @unchecked Sendable {
    private(set) var mappings: [String: CardTraderMapping] = [:]
    func mapping(forVariantID variantID: String) -> CardTraderMapping? {
        mappings[variantID]
    }
    func save(_ mapping: CardTraderMapping) { mappings[mapping.variantID] = mapping }
    func removeAllMappings() { mappings = [:] }
}

private final class FakeQuoteCache: CardTraderQuoteCaching, @unchecked Sendable {
    private(set) var stored: [String: CardTraderQuote] = [:]
    func cachedQuote(forKey key: String) -> CardTraderQuote? { stored[key] }
    func save(_ quote: CardTraderQuote, forKey key: String) { stored[key] = quote }
    func removeAllQuotes() { stored = [:] }
}

/// Scripted provider: validation result, one expansion/blueprint set,
/// and a fixed Zero quote. Records calls so "disabled means no
/// network" is assertable.
private final class FakeProvider: CardTraderProvider, @unchecked Sendable {
    var validationError: CardTraderError?
    var blueprintsToReturn: [CardTraderBlueprint] = []
    private(set) var validateCalls = 0
    private(set) var quoteCalls = 0
    private(set) var expansionCalls = 0

    func validateToken(_ token: String) async throws -> CardTraderAccountInfo {
        validateCalls += 1
        if let validationError { throw validationError }
        return CardTraderAccountInfo(username: "mauro")
    }

    func quote(
        _ request: CardTraderQuoteRequest, token: String
    ) async throws -> CardTraderQuote {
        quoteCalls += 1
        return BuildCardTraderQuoteUseCase().execute(
            request: request,
            offers: [
                CardTraderOffer(
                    blueprintID: request.blueprintID, priceCents: 4400,
                    currencyCode: "EUR", quantity: 3,
                    rawCondition: "Near Mint", rawLanguage: "it",
                    sellerUsername: "zero-seller", isZeroEligible: true
                )
            ],
            fetchedAt: Date(timeIntervalSince1970: 5_000)
        )
    }

    func expansions(token: String) async throws -> [CardTraderExpansion] {
        expansionCalls += 1
        return [CardTraderExpansion(id: 7, name: "151", code: "MEW")]
    }

    func blueprints(
        expansionID: Int, token: String
    ) async throws -> [CardTraderBlueprint] {
        blueprintsToReturn
    }
}

@MainActor
@Suite(.serialized)
final class CardTraderSettingsTests {
    private func makeWorkspace(
        provider: FakeProvider = FakeProvider(),
        preferences: FakePreferencesRepository = FakePreferencesRepository(),
        tokenStore: FakeTokenStore = FakeTokenStore(),
        mappingStore: FakeMappingStore = FakeMappingStore(),
        quoteCache: FakeQuoteCache = FakeQuoteCache()
    ) -> CardTraderWorkspace {
        CardTraderWorkspace(
            preferencesRepository: preferences,
            tokenStore: tokenStore,
            provider: provider,
            mappingStore: mappingStore,
            quoteCache: quoteCache,
            logger: ConsoleAppLogger()
        )
    }

    @Test
    func testOptInDefaultsOffAndTokenLivesOnlyInTokenStore() async {
        let preferences = FakePreferencesRepository()
        let tokenStore = FakeTokenStore()
        let viewModel = CardTraderSettingsViewModel(
            workspace: makeWorkspace(
                preferences: preferences, tokenStore: tokenStore
            )
        )
        #expect(!(viewModel.isEnabled))
        #expect(!(viewModel.hasStoredToken))

        viewModel.setEnabled(true)
        viewModel.tokenInput = "  pasted-jwt  "
        await viewModel.saveToken()

        #expect(viewModel.hasStoredToken)
        #expect((viewModel.tokenInput) == "")
        #expect((tokenStore.stored) == "pasted-jwt")
        // Preferences (UserDefaults) must never contain the token.
        let encoded = try? JSONEncoder().encode(preferences.saved)
        #expect(!(String(decoding: encoded ?? Data(), as: UTF8.self).contains("pasted-jwt")))
    }

    @Test
    func testRejectedTokenIsNeverSaved() async {
        let provider = FakeProvider()
        provider.validationError = .unauthorized
        let tokenStore = FakeTokenStore()
        let viewModel = CardTraderSettingsViewModel(
            workspace: makeWorkspace(provider: provider, tokenStore: tokenStore)
        )
        viewModel.setEnabled(true)
        viewModel.tokenInput = "bad-jwt"
        await viewModel.saveToken()
        #expect((tokenStore.stored) == nil)
        #expect(!(viewModel.hasStoredToken))
        #expect((viewModel.errorMessage) != nil)
    }

    @Test
    func testRemoveTokenAlsoClearsMappingsAndCache() async {
        let mappingStore = FakeMappingStore()
        mappingStore.save(CardTraderMapping(
            variantID: "v1", blueprintID: 100,
            source: .userConfirmed, confirmedAt: Date()
        ))
        let quoteCache = FakeQuoteCache()
        let viewModel = CardTraderSettingsViewModel(
            workspace: makeWorkspace(
                mappingStore: mappingStore, quoteCache: quoteCache
            )
        )
        viewModel.setEnabled(true)
        viewModel.tokenInput = "jwt"
        await viewModel.saveToken()
        viewModel.removeToken()
        #expect(!(viewModel.hasStoredToken))
        #expect(mappingStore.mappings.isEmpty)
        #expect(quoteCache.stored.isEmpty)
    }

    @Test
    func testServiceMakesNoRequestsWhileDisabledOrTokenless() async throws {
        let provider = FakeProvider()
        let reference = CardTraderCardReference(
            variantID: "v1", name: "Gengar ex", setCode: "sv03.5",
            setAbbreviation: "MEW", setName: "151", collectorNumber: "154"
        )
        let disabled = CardTraderQuoteService(
            workspace: makeWorkspace(provider: provider)
        )
        let disabledOutcome = try await disabled.outcome(for: reference)
        #expect(disabledOutcome == .disabled)

        let preferences = FakePreferencesRepository()
        preferences.save(CardTraderPreferences(isEnabled: true))
        let tokenless = CardTraderQuoteService(
            workspace: makeWorkspace(provider: provider, preferences: preferences)
        )
        let tokenlessOutcome = try await tokenless.outcome(for: reference)
        #expect(tokenlessOutcome == .noToken)
        #expect((provider.quoteCalls) == 0)
        #expect((provider.expansionCalls) == 0)
    }

    @Test
    func testServiceAutoMapsUniqueBlueprintThenQuotes() async throws {
        let provider = FakeProvider()
        provider.blueprintsToReturn = [
            CardTraderBlueprint(
                id: 100, name: "Gengar ex", expansionID: 7,
                collectorNumber: "154", version: nil
            )
        ]
        let preferences = FakePreferencesRepository()
        preferences.save(CardTraderPreferences(isEnabled: true))
        let tokenStore = FakeTokenStore()
        tokenStore.stored = "jwt"
        let mappingStore = FakeMappingStore()
        let service = CardTraderQuoteService(
            workspace: makeWorkspace(
                provider: provider, preferences: preferences,
                tokenStore: tokenStore, mappingStore: mappingStore
            )
        )
        let reference = CardTraderCardReference(
            variantID: "v1", name: "Gengar ex", setCode: "sv03.5",
            setAbbreviation: "MEW", setName: "151", collectorNumber: "154"
        )
        let outcome = try await service.outcome(for: reference)
        guard case .quote(let quote) = outcome else {
            Issue.record(Comment(rawValue: "expected quote, got \(outcome)"))
            return
        }
        #expect((quote.minimumZeroPriceEUR) == 44.0)
        #expect((mappingStore.mappings["v1"]?.source) == .automatic)

        // Second lookup reuses the stored mapping: no expansion fetch.
        _ = try await service.outcome(for: reference)
        #expect((provider.expansionCalls) == 1)
        #expect((provider.quoteCalls) == 2)
    }

    @Test
    func testServiceSurfacesAmbiguousMappingForConfirmation() async throws {
        let provider = FakeProvider()
        provider.blueprintsToReturn = [
            CardTraderBlueprint(
                id: 100, name: "Gengar ex", expansionID: 7,
                collectorNumber: "154", version: "Normal"
            ),
            CardTraderBlueprint(
                id: 101, name: "Gengar ex", expansionID: 7,
                collectorNumber: "154", version: "Reverse Holo"
            )
        ]
        let preferences = FakePreferencesRepository()
        preferences.save(CardTraderPreferences(isEnabled: true))
        let tokenStore = FakeTokenStore()
        tokenStore.stored = "jwt"
        let mappingStore = FakeMappingStore()
        let service = CardTraderQuoteService(
            workspace: makeWorkspace(
                provider: provider, preferences: preferences,
                tokenStore: tokenStore, mappingStore: mappingStore
            )
        )
        let reference = CardTraderCardReference(
            variantID: "v1", name: "Gengar ex", setCode: "sv03.5",
            setAbbreviation: "MEW", setName: "151", collectorNumber: "154"
        )
        let outcome = try await service.outcome(for: reference)
        guard case .needsConfirmation(_, let candidates) = outcome else {
            Issue.record(Comment(rawValue: "expected needsConfirmation, got \(outcome)"))
            return
        }
        #expect((candidates.count) == 2)
        #expect(mappingStore.mappings.isEmpty)
        #expect((provider.quoteCalls) == 0)

        service.confirmMapping(candidate: candidates[1], reference: reference)
        #expect((mappingStore.mappings["v1"]?.blueprintID) == 101)
        #expect((mappingStore.mappings["v1"]?.source) == .userConfirmed)
    }

    @Test
    func testSecretInputClearsOnToggleOffAndDisappearAndIsCapped() {
        let viewModel = CardTraderSettingsViewModel(workspace: makeWorkspace())
        viewModel.setEnabled(true)
        viewModel.tokenInput = "pasted-but-unsaved"
        viewModel.setEnabled(false)
        #expect((viewModel.tokenInput) == "")

        viewModel.setEnabled(true)
        viewModel.tokenInput = "pasted-again"
        viewModel.clearSecretInput()
        #expect((viewModel.tokenInput) == "")

        viewModel.tokenInput = String(
            repeating: "t",
            count: CardTraderSettingsViewModel.maximumTokenInputLength + 100
        )
        #expect((viewModel.tokenInput.count) == (CardTraderSettingsViewModel.maximumTokenInputLength))
    }
}
