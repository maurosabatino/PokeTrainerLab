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
    func testExactJapaneseEditionArtworkDoesNotLeakAcrossVariants() {
        let normal = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "071",
            language: .japanese, variantID: "PMCG1-071_ja-JP"
        )
        let noRarity = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "71",
            language: .japanese, variantID: "PMCG1-071_ja-JP__normal+subtype-no-rarity"
        )
        XCTAssertEqual(normal.front?.absoluteString, "https://pokeka-chart.com/assets/card-images/1st1074.jpg")
        XCTAssertEqual(noRarity.front?.absoluteString, "https://pokeka-chart.com/assets/card-images/1st1074-first.jpg")
        XCTAssertEqual(normal.artworkLanguage, .japanese)
        XCTAssertEqual(noRarity.artworkLanguage, .japanese)
        let unknown = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "071",
            language: .japanese, variantID: "PMCG1-071_ja-JP__unknown"
        )
        XCTAssertNil(unknown.front)
        let mismatched = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG3", number: "071",
            language: .japanese, variantID: "PMCG1-071_ja-JP"
        )
        XCTAssertNil(mismatched.front)
    }

    func testUnnumberedBasicEnergyDoesNotInventNoRarityEditionArtwork() {
        let normal = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "097",
            language: .japanese, variantID: "PMCG1-097_ja-JP"
        )
        let unverified = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "097",
            language: .japanese, variantID: "PMCG1-097_ja-JP__normal+subtype-no-rarity"
        )
        XCTAssertEqual(normal.front?.absoluteString, "https://pokeka-chart.com/assets/card-images/1st1s001.jpg")
        XCTAssertNil(unverified.front)
    }

    func testDistinctRuinWallIllustrationsAndWebEdition() {
        let kabuto = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "neo2", number: "054",
            language: .japanese, variantID: "neo2-054_ja-JP"
        )
        let aerodactyl = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "neo2", number: "057",
            language: .japanese, variantID: "neo2-057_ja-JP"
        )
        XCTAssertEqual(kabuto.front?.lastPathComponent, "neo2054.jpg")
        XCTAssertEqual(aerodactyl.front?.lastPathComponent, "neo2055.jpg")
        let first = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "web1", number: "032",
            language: .japanese, variantID: "web1-032_ja-JP__normal+stamp-1st-edition"
        )
        let unlimited = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "web1", number: "032",
            language: .japanese, variantID: "web1-032_ja-JP"
        )
        XCTAssertEqual(first.front?.absoluteString, "https://pcg-search.com/img/web/web0032.png")
        XCTAssertNil(unlimited.front)
    }

    func testBrandingIndexIsExactAndProviderBounded() {
        let urls = RecoveredCatalogArtwork.brandingURLs(set: "me01", language: CardLanguage(identifier: "de-DE"))
        XCTAssertFalse(urls.isEmpty)
        XCTAssertTrue(urls.allSatisfy { $0.scheme == "https" && $0.host == "www.pokemon.com" })
        XCTAssertTrue(RecoveredCatalogArtwork.brandingURLs(set: "invalid-synthetic", language: .appDefault).isEmpty)
    }
}
