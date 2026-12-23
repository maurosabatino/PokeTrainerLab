import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

@MainActor
@Suite(.serialized)
final class ImageDownloadPolicyTests {
    @Test
    func test_defaultPolicyNeverIncludesCardImages() {
        let policy = ImageDownloadPolicy.dataAndBrandingOnly
        #expect(!(policy.includesCardImages(for: set("one"))))
        #expect(!(policy.includesCardImages(for: set("two", language: .appDefault))))
    }

    @Test
    func test_optInIsPerSetAndPerLanguage() {
        let opted = set("one")
        let policy = ImageDownloadPolicy(cardImageOptInSetKeys: [ImageDownloadPolicy.setKey(for: opted)])
        #expect(policy.includesCardImages(for: opted))
        #expect(!(policy.includesCardImages(for: set("two"))))
        #expect(!(policy.includesCardImages(for: set("one", language: .appDefault))))
    }

    @Test
    func test_brandingURLsAreLogoThenSymbolDeduplicatedAndSkipMissing() {
        let full = set("one", logo: "https://example.com/logo.png", symbol: "https://example.com/symbol.png")
        #expect((ImageDownloadPolicy.brandingURLs(for: full).map(\.absoluteString)) == ["https://example.com/logo.png", "https://example.com/symbol.png"])
        let duplicate = set("one", logo: "https://example.com/logo.png", symbol: "https://example.com/logo.png")
        #expect((ImageDownloadPolicy.brandingURLs(for: duplicate).count) == 1)
        #expect(ImageDownloadPolicy.brandingURLs(for: set("one")).isEmpty)
        let symbolOnly = set("one", symbol: "https://example.com/symbol.png")
        #expect((ImageDownloadPolicy.brandingURLs(for: symbolOnly).count) == 1)
    }

    @Test
    func test_estimateScalesWithCardCountAndNeverGoesNegative() {
        #expect((ImageDownloadPolicy.estimatedCardImageBytes(cardCount: 0)) == 0)
        #expect((ImageDownloadPolicy.estimatedCardImageBytes(cardCount: -5)) == 0)
        #expect((ImageDownloadPolicy.estimatedCardImageBytes(cardCount: 100)) == (100 * ImageDownloadPolicy.estimatedBytesPerCardImage))
    }

    @Test
    func test_prefetchRequestClampsConcurrency() {
        #expect((ImagePrefetchRequest(sets: [], kind: .cardImages, maxConcurrent: 0).maxConcurrent) == 1)
        #expect((ImagePrefetchRequest(sets: [], kind: .setBranding, maxConcurrent: 99).maxConcurrent) == 8)
        #expect((ImagePrefetchRequest(sets: [], kind: .cardImages, maxConcurrent: 4).maxConcurrent) == 4)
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
