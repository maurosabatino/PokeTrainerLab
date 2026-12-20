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

    private func set(
        _ code: String, language: CardLanguage = .english, logo: String? = nil, symbol: String? = nil
    ) -> CardSet {
        CardSet(
            id: code, code: code, name: code, abbreviation: code, language: language,
            recordsCount: 1, totalCount: 1, logoURL: logo, symbolURL: symbol,
            seriesID: "test", sortOrder: 0
        )
    }

}
