import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class RecoveredCatalogArtworkTests: XCTestCase {
    func testExactMcDonaldsFallbackUsesVerifiedDirectImage() throws {
        let got = RecoveredCatalogArtwork.images(upstream: nil, provider: .tcgDex,
            set: "2024sv", number: "001", language: .appDefault)
        XCTAssertEqual(got.front?.host, "img.cardcorpus.com")
        XCTAssertEqual(got.artworkLanguage, .english)
        XCTAssertEqual(got.front?.lastPathComponent, "c71259ce151383b659aad6a9ce19adc4.avif")
        let persisted = RecoveredCatalogArtwork.images(upstream: got.front, provider: .tcgDex,
            set: "2024sv", number: "001", language: .appDefault)
        XCTAssertEqual(persisted.front, got.front)
        XCTAssertEqual(persisted.artworkLanguage, .english)
    }
    func testJapaneseVintageDoesNotUseWesternPrinting() throws {
        let got = RecoveredCatalogArtwork.images(upstream: nil, provider: .tcgDex,
            set: "ADV1", number: "001", language: .japanese)
        XCTAssertEqual(got.front?.host, "img.cardcorpus.com")
        XCTAssertEqual(got.artworkLanguage, .japanese)
        let unrelated = RecoveredCatalogArtwork.images(upstream: nil, provider: .tcgDex,
            set: "2024sv", number: "001", language: .japanese)
        XCTAssertNil(unrelated.front)
    }
    func testLocalizedReferenceRemainsFirstWithEnglishFallback() throws {
        let localized = try XCTUnwrap(URL(string: "https://assets.tcgdex.net/it/mc/2024sv/001/high.webp"))
        let got = RecoveredCatalogArtwork.images(upstream: localized, provider: .tcgDex,
            set: "2024sv", number: "001", language: .appDefault)
        XCTAssertEqual(got.front, localized)
        XCTAssertEqual(got.frontCandidates.last?.host, "img.cardcorpus.com")
    }
    func testBrandingIndexIsExactAndProviderBounded() {
        let urls = RecoveredCatalogArtwork.brandingURLs(set: "me01", language: CardLanguage(identifier: "de-DE"))
        XCTAssertFalse(urls.isEmpty)
        XCTAssertTrue(urls.allSatisfy { $0.scheme == "https" && $0.host == "www.pokemon.com" })
        XCTAssertTrue(RecoveredCatalogArtwork.brandingURLs(set: "invalid-synthetic", language: .appDefault).isEmpty)
    }
}
