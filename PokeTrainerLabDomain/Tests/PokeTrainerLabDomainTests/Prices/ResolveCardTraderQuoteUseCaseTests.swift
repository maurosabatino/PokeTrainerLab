import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class ResolveCardTraderQuoteUseCaseTests {
    @Test
    func testAmbiguousPrintingRequiresExplicitSelectionBeforeFetchingAQuote() async throws {
        let provider = QuoteProvider()
        let mappings = QuoteMappingStore()
        let resolve = ResolveCardTraderQuoteUseCase(provider: provider, mappings: mappings)
        let reference = CardTraderCardReference(
            variantID: "mew-1", name: "Bulbasaur", setCode: "mew", setAbbreviation: "MEW",
            setName: "151", collectorNumber: "1"
        )
        let preferences = CardTraderPreferences(isEnabled: true)
        let first = try await resolve.execute(
            reference: reference, preferences: preferences, token: "fake-token", forceRefresh: false
        )
        guard case let .needsConfirmation(candidates) = first else {
            Issue.record(Comment(rawValue: "Expected explicit printing selection"))
            return
        }
        let requestsBeforeSelection = await provider.requests
        #expect(requestsBeforeSelection.isEmpty)
        #expect((mappings.mapping(forVariantID: reference.variantID)) == nil)
        let candidate = try #require(candidates.first { $0.id == 101 })
        resolve.confirm(candidate, for: reference)

        let confirmed = try await resolve.execute(
            reference: reference, preferences: preferences, token: "fake-token", forceRefresh: true
        )
        guard case let .quoted(quote) = confirmed else { Issue.record(Comment(rawValue: "Expected Zero quote")); return }
        #expect((quote.blueprintID) == 101)
        let requests = await provider.requests
        #expect((requests.map(\.forceRefresh)) == [true])
        #expect((mappings.mapping(forVariantID: reference.variantID)?.source) == .userConfirmed)
    }
    @Test
    func testVerifiedBlueprintSkipsExportsAndPersistsOnlyExactPrintingMapping() async throws {
        let provider = QuoteProvider()
        let mappings = QuoteMappingStore()
        let reference = CardTraderCardReference(variantID: "me05-107_it-IT", name: "Scambio di Energia", setCode: "me05",
            setAbbreviation: "PBL", setName: nil, collectorNumber: "107", language: .italian, sourceProvider: .tcgDex)
        let evidence = QuoteIdentityStub(CardTraderMappingEvidence(variantID: reference.variantID, language: .italian, blueprintID: 399453))
        let resolver = ResolveCardTraderQuoteUseCase(provider: provider, mappings: mappings, identityProvider: evidence)
        let prefs = CardTraderPreferences(isEnabled: true)
        _ = try await resolver.execute(reference: reference, preferences: prefs, token: "fake", forceRefresh: false)
        _ = try await resolver.execute(reference: reference, preferences: prefs, token: "fake", forceRefresh: false)
        #expect(await provider.requests.map(\.blueprintID) == [399453, 399453])
        #expect(await provider.expansionRequests == 0)
        #expect(await evidence.requests == 1)
        #expect(mappings.mapping(forVariantID: reference.variantID)?.blueprintID == 399453)
        #expect(mappings.mapping(forVariantID: reference.variantID + "__reverse") == nil)
    }

    @Test
    func testUserConfirmedMappingTakesPrecedenceOverCatalogEvidence() async throws {
        let provider = QuoteProvider()
        let mappings = QuoteMappingStore()
        let reference = CardTraderCardReference(variantID: "me05-107_it-IT", name: "Scambio di Energia", setCode: "me05",
            setAbbreviation: "PBL", setName: nil, collectorNumber: "107", language: .italian, sourceProvider: .tcgDex)
        mappings.save(.init(variantID: reference.variantID, blueprintID: 10, source: .userConfirmed, confirmedAt: Date()))
        let evidence = QuoteIdentityStub(CardTraderMappingEvidence(variantID: reference.variantID, language: .italian, blueprintID: 399453))
        let resolver = ResolveCardTraderQuoteUseCase(provider: provider, mappings: mappings, identityProvider: evidence)
        _ = try await resolver.execute(reference: reference, preferences: .init(isEnabled: true), token: "fake", forceRefresh: true)
        #expect(await evidence.requests == 0)
        #expect(await provider.requests.map(\.blueprintID) == [10])
    }

}

private actor QuoteProvider: CardTraderProvider {
    private(set) var requests: [CardTraderQuoteRequest] = []
    private(set) var expansionRequests = 0

    func validateToken(_: String) async throws -> CardTraderAccountInfo { .init(username: nil) }

    func expansions(token _: String) async throws -> [CardTraderExpansion] {
        expansionRequests += 1
        return [.init(id: 5, name: "151", code: "MEW")]
    }

    func blueprints(expansionID: Int, token _: String) async throws -> [CardTraderBlueprint] {
        [
            .init(id: 100, name: "Bulbasaur", expansionID: expansionID, collectorNumber: "001", version: nil),
            .init(id: 101, name: "Bulbasaur", expansionID: expansionID, collectorNumber: "001", version: "Reverse")
        ]
    }

    func quote(_ request: CardTraderQuoteRequest, token _: String) async throws -> CardTraderQuote {
        requests.append(request)
        return BuildCardTraderQuoteUseCase().execute(
            request: request, offers: [], fetchedAt: Date(timeIntervalSince1970: 1)
        )
    }
}

private final class QuoteMappingStore: CardTraderMappingStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var mappings: [String: CardTraderMapping] = [:]

    func mapping(forVariantID variantID: String) -> CardTraderMapping? { lock.withLock { mappings[variantID] } }
    func save(_ mapping: CardTraderMapping) { lock.withLock { mappings[mapping.variantID] = mapping } }
    func removeAllMappings() { lock.withLock { mappings.removeAll() } }
}

private actor QuoteIdentityStub: CardTraderIdentityProviding {
    private(set) var requests = 0
    private let value: CardTraderMappingEvidence
    init(_ value: CardTraderMappingEvidence) { self.value = value }
    func cardTraderEvidence(for reference: CardTraderCardReference) async throws -> CardTraderMappingEvidence? {
        requests += 1
        return value
    }
}
