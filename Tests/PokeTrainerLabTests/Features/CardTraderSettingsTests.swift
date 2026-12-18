import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import XCTest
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
final class CardTraderSettingsTests: XCTestCase {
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

    func testOptInDefaultsOffAndTokenLivesOnlyInTokenStore() async throws {
        let preferences = FakePreferencesRepository()
        let tokenStore = FakeTokenStore()
        let viewModel = CardTraderSettingsViewModel(
            workspace: makeWorkspace(
                preferences: preferences, tokenStore: tokenStore
            )
        )
        XCTAssertFalse(viewModel.isEnabled)
        XCTAssertFalse(viewModel.hasStoredToken)

        viewModel.setEnabled(true)
        viewModel.tokenInput = "  pasted-jwt  "
        await viewModel.saveToken()

        XCTAssertTrue(viewModel.hasStoredToken)
        XCTAssertEqual(viewModel.tokenInput, "")
        XCTAssertEqual(tokenStore.stored, "pasted-jwt")
        // Preferences (UserDefaults) must never contain the token.
        let encoded = try JSONEncoder().encode(preferences.saved)
        let json = try XCTUnwrap(String(bytes: encoded, encoding: .utf8))
        XCTAssertFalse(json.contains("pasted-jwt"))
    }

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
        XCTAssertNil(tokenStore.stored)
        XCTAssertFalse(viewModel.hasStoredToken)
        XCTAssertNotNil(viewModel.errorMessage)
    }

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
        XCTAssertFalse(viewModel.hasStoredToken)
        XCTAssertTrue(mappingStore.mappings.isEmpty)
        XCTAssertTrue(quoteCache.stored.isEmpty)
    }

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
        XCTAssertEqual(disabledOutcome, .disabled)

        let preferences = FakePreferencesRepository()
        preferences.save(CardTraderPreferences(isEnabled: true))
        let tokenless = CardTraderQuoteService(
            workspace: makeWorkspace(provider: provider, preferences: preferences)
        )
        let tokenlessOutcome = try await tokenless.outcome(for: reference)
        XCTAssertEqual(tokenlessOutcome, .noToken)
        XCTAssertEqual(provider.quoteCalls, 0)
        XCTAssertEqual(provider.expansionCalls, 0)
    }

    func testDeckCostPricesOnlyCoveredCopies() async {
        let provider = FakeProvider()
        let preferences = FakePreferencesRepository()
        preferences.save(CardTraderPreferences(isEnabled: true))
        let tokens = FakeTokenStore()
        tokens.stored = "test-token"
        let mappings = FakeMappingStore()
        mappings.save(.init(variantID: "v1", blueprintID: 100, source: .userConfirmed, confirmedAt: .distantPast))
        let service = CardTraderQuoteService(workspace: makeWorkspace(
            provider: provider, preferences: preferences, tokenStore: tokens, mappingStore: mappings
        ))
        let reference = CardTraderCardReference(
            variantID: "v1", name: "Gengar ex", setCode: "sv03.5",
            setAbbreviation: "MEW", setName: "151", collectorNumber: "154"
        )
        let outcome = await service.deckCost(lines: [
            .init(deckLimitID: "gengar", name: "Gengar ex", missingCopies: 4, reference: reference)
        ])
        XCTAssertEqual(outcome.cost.coveredTotalEUR, 132)
        XCTAssertEqual(outcome.cost.lines.first?.coveredCopies, 3)
        XCTAssertEqual(outcome.cost.partiallyCoveredLineCount, 1)
    }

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
            return XCTFail("expected quote, got \(outcome)")
        }
        XCTAssertEqual(quote.minimumZeroPriceEUR, 44.0)
        XCTAssertEqual(mappingStore.mappings["v1"]?.source, .automatic)

        // Second lookup reuses the stored mapping: no expansion fetch.
        _ = try await service.outcome(for: reference)
        XCTAssertEqual(provider.expansionCalls, 1)
        XCTAssertEqual(provider.quoteCalls, 2)
    }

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
            return XCTFail("expected needsConfirmation, got \(outcome)")
        }
        XCTAssertEqual(candidates.count, 2)
        XCTAssertTrue(mappingStore.mappings.isEmpty)
        XCTAssertEqual(provider.quoteCalls, 0)

        service.confirmMapping(candidate: candidates[1], reference: reference)
        XCTAssertEqual(mappingStore.mappings["v1"]?.blueprintID, 101)
        XCTAssertEqual(mappingStore.mappings["v1"]?.source, .userConfirmed)
    }
}
