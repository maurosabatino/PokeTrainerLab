import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class ImageDownloadPolicyTests: XCTestCase {
    func test_defaultPolicyNeverIncludesCardImages() {
        let policy = ImageDownloadPolicy.dataAndBrandingOnly
        XCTAssertFalse(policy.includesCardImages(for: set("one")))
        XCTAssertFalse(policy.includesCardImages(for: set("two", language: .appDefault)))
    }

    func test_optInIsPerSetAndPerLanguage() {
        let opted = set("one")
        let policy = ImageDownloadPolicy(cardImageOptInSetKeys: [ImageDownloadPolicy.setKey(for: opted)])
        XCTAssertTrue(policy.includesCardImages(for: opted))
        XCTAssertFalse(policy.includesCardImages(for: set("two")))
        XCTAssertFalse(policy.includesCardImages(for: set("one", language: .appDefault)))
    }

    func test_brandingURLsAreLogoThenSymbolDeduplicatedAndSkipMissing() {
        let full = set("one", logo: "https://example.com/logo.png", symbol: "https://example.com/symbol.png")
        XCTAssertEqual(
            ImageDownloadPolicy.brandingURLs(for: full).map(\.absoluteString),
            ["https://example.com/logo.png", "https://example.com/symbol.png"]
        )
        let duplicate = set("one", logo: "https://example.com/logo.png", symbol: "https://example.com/logo.png")
        XCTAssertEqual(ImageDownloadPolicy.brandingURLs(for: duplicate).count, 1)
        XCTAssertTrue(ImageDownloadPolicy.brandingURLs(for: set("one")).isEmpty)
        let symbolOnly = set("one", symbol: "https://example.com/symbol.png")
        XCTAssertEqual(ImageDownloadPolicy.brandingURLs(for: symbolOnly).count, 1)
    }

    func test_estimateScalesWithCardCountAndNeverGoesNegative() {
        XCTAssertEqual(ImageDownloadPolicy.estimatedCardImageBytes(cardCount: 0), 0)
        XCTAssertEqual(ImageDownloadPolicy.estimatedCardImageBytes(cardCount: -5), 0)
        XCTAssertEqual(
            ImageDownloadPolicy.estimatedCardImageBytes(cardCount: 100),
            100 * ImageDownloadPolicy.estimatedBytesPerCardImage
        )
    }

    func test_prefetchRequestClampsConcurrency() {
        XCTAssertEqual(ImagePrefetchRequest(sets: [], kind: .cardImages, maxConcurrent: 0).maxConcurrent, 1)
        XCTAssertEqual(ImagePrefetchRequest(sets: [], kind: .setBranding, maxConcurrent: 99).maxConcurrent, 8)
        XCTAssertEqual(ImagePrefetchRequest(sets: [], kind: .cardImages, maxConcurrent: 4).maxConcurrent, 4)
    }

    func test_openSetPrefetchIsScopedToThatSetWithBoundedConcurrency() async {
        let prefetch = PolicyPrefetchStub()
        let model = ExpansionViewModel(
            set: set("one"), cardRepository: PolicyCardRepository(cards: [card("one-1")]),
            imagePrefetch: prefetch
        )
        await model.load()
        await model.prefetchOpenSetImages()
        let requests = await prefetch.requests
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.sets.map(\.code), ["one"])
        XCTAssertEqual(requests.first?.kind, .cardImages)
        XCTAssertEqual(requests.first?.maxConcurrent, 4)
        XCTAssertNil(model.imagePrefetchProgress)
        XCTAssertFalse(model.canManageOfflineImages)
    }

    func test_openSetPrefetchDoesNothingBeforeCardsLoad() async {
        let prefetch = PolicyPrefetchStub()
        let model = ExpansionViewModel(
            set: set("one"), cardRepository: PolicyCardRepository(cards: []),
            imagePrefetch: prefetch
        )
        await model.prefetchOpenSetImages()
        let requests = await prefetch.requests
        XCTAssertTrue(requests.isEmpty)
    }

    private func set(
        _ code: String, language: CardLanguage = .english, logo: String? = nil, symbol: String? = nil
    ) -> CardSet {
        CardSet(
            id: code, code: code, name: code, abbreviation: code, language: language,
            recordsCount: 1, totalCount: 1, logoURL: logo, symbolURL: symbol,
            seriesID: "test", sortOrder: 0
        )
    }

    private func card(_ id: String) -> PokemonCard {
        PokemonCard(
            id: id, identity: CardIdentity(variantID: id, functionalCardID: id, deckLimitID: id, localizedNameKey: id),
            name: id, cardType: .pokemon, language: .english, setCode: "one",
            collectorNumber: CollectorNumber(full: "1", numerator: "1", denominator: "", numeric: 1),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil)
        )
    }
}

private actor PolicyPrefetchStub: BackgroundImagePrefetching {
    private(set) var requests: [ImagePrefetchRequest] = []

    func execute(
        request: ImagePrefetchRequest,
        language _: CardLanguage,
        onProgress: (@Sendable (ImagePrefetchProgress) -> Void)?
    ) async -> ImagePrefetchResult {
        requests.append(request)
        onProgress?(.init(total: 1, completed: 1))
        return .init(total: 1, completed: 1, failed: 0)
    }
}

private struct PolicyCardRepository: CardRepository {
    let cards: [PokemonCard]

    func cards() async throws -> [PokemonCard] { cards }
    func cards(set _: CardSet) async throws -> [PokemonCard] { cards }
    func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard {
        guard let first = cards.first else { throw URLError(.fileDoesNotExist) }
        return first
    }

    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] { cards }
    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] { cards }
    func cards(setAbbreviation _: String, collectorNumber _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        cards
    }
}
