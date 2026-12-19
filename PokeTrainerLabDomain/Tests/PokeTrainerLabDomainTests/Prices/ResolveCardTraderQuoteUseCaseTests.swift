import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class ResolveCardTraderQuoteUseCaseTests: XCTestCase {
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
            return XCTFail("Expected explicit printing selection")
        }
        let requestsBeforeSelection = await provider.requests
        XCTAssertTrue(requestsBeforeSelection.isEmpty)
        XCTAssertNil(mappings.mapping(forVariantID: reference.variantID))
        let candidate = try XCTUnwrap(candidates.first { $0.id == 101 })
        resolve.confirm(candidate, for: reference)

        let confirmed = try await resolve.execute(
            reference: reference, preferences: preferences, token: "fake-token", forceRefresh: true
        )
        guard case let .quoted(quote) = confirmed else { return XCTFail("Expected Zero quote") }
        XCTAssertEqual(quote.blueprintID, 101)
        let requests = await provider.requests
        XCTAssertEqual(requests.map(\.forceRefresh), [true])
        XCTAssertEqual(mappings.mapping(forVariantID: reference.variantID)?.source, .userConfirmed)
    }
}

private actor QuoteProvider: CardTraderProvider {
    private(set) var requests: [CardTraderQuoteRequest] = []

    func validateToken(_: String) async throws -> CardTraderAccountInfo { .init(username: nil) }

    func expansions(token _: String) async throws -> [CardTraderExpansion] {
        [.init(id: 5, name: "151", code: "MEW")]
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
