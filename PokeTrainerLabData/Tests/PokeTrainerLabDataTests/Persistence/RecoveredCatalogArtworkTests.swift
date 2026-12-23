import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class RecoveredCatalogArtworkTests {
    @Test
    func testExactMcDonaldsFallbackUsesVerifiedDirectImage() throws {
        let got = RecoveredCatalogArtwork.images(upstream: nil, provider: .tcgDex,
                                                 set: "2024sv", number: "001", language: .appDefault)
        #expect((got.front?.host) == "img.cardcorpus.com")
        #expect((got.artworkLanguage) == .english)
        #expect((got.front?.lastPathComponent) == "c71259ce151383b659aad6a9ce19adc4.avif")
        let persisted = RecoveredCatalogArtwork.images(upstream: got.front, provider: .tcgDex,
                                                       set: "2024sv", number: "001", language: .appDefault)
        #expect((persisted.front) == (got.front))
        #expect((persisted.artworkLanguage) == .english)
    }
    @Test
    func testJapaneseVintageDoesNotUseWesternPrinting() throws {
        let got = RecoveredCatalogArtwork.images(upstream: nil, provider: .tcgDex,
                                                 set: "ADV1", number: "001", language: .japanese)
        #expect((got.front?.host) == "img.cardcorpus.com")
        #expect((got.artworkLanguage) == .japanese)
        let unrelated = RecoveredCatalogArtwork.images(upstream: nil, provider: .tcgDex,
                                                       set: "2024sv", number: "001", language: .japanese)
        #expect((unrelated.front) == nil)
    }
    @Test
    func testLocalizedReferenceRemainsFirstWithEnglishFallback() throws {
        let localized = try #require(URL(string: "https://assets.tcgdex.net/it/mc/2024sv/001/high.webp"))
        let got = RecoveredCatalogArtwork.images(upstream: localized, provider: .tcgDex,
                                                 set: "2024sv", number: "001", language: .appDefault)
        #expect((got.front) == localized)
        #expect((got.frontCandidates.last?.host) == "img.cardcorpus.com")
    }
    @Test
    func testExactJapaneseEditionArtworkDoesNotLeakAcrossVariants() {
        let normal = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "071",
            language: .japanese, variantID: "PMCG1-071_ja-JP"
        )
        let noRarity = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "71",
            language: .japanese, variantID: "PMCG1-071_ja-JP__normal+subtype-no-rarity"
        )
        #expect((normal.front?.absoluteString) == "https://pokeka-chart.com/assets/card-images/1st1074.jpg")
        #expect((noRarity.front?.absoluteString) == "https://pokeka-chart.com/assets/card-images/1st1074-first.jpg")
        #expect((normal.artworkLanguage) == .japanese)
        #expect((noRarity.artworkLanguage) == .japanese)
        let unknown = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "071",
            language: .japanese, variantID: "PMCG1-071_ja-JP__unknown"
        )
        #expect((unknown.front) == nil)
        let mismatched = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG3", number: "071",
            language: .japanese, variantID: "PMCG1-071_ja-JP"
        )
        #expect((mismatched.front) == nil)
    }

    @Test
    func testUnnumberedBasicEnergyDoesNotInventNoRarityEditionArtwork() {
        let normal = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "097",
            language: .japanese, variantID: "PMCG1-097_ja-JP"
        )
        let unverified = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "PMCG1", number: "097",
            language: .japanese, variantID: "PMCG1-097_ja-JP__normal+subtype-no-rarity"
        )
        #expect((normal.front?.absoluteString) == "https://pokeka-chart.com/assets/card-images/1st1s001.jpg")
        #expect((unverified.front) == nil)
    }

    @Test
    func testDistinctRuinWallIllustrationsAndWebEdition() {
        let kabuto = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "neo2", number: "054",
            language: .japanese, variantID: "neo2-054_ja-JP"
        )
        let aerodactyl = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "neo2", number: "057",
            language: .japanese, variantID: "neo2-057_ja-JP"
        )
        #expect((kabuto.front?.lastPathComponent) == "neo2054.jpg")
        #expect((aerodactyl.front?.lastPathComponent) == "neo2055.jpg")
        let first = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "web1", number: "032",
            language: .japanese, variantID: "web1-032_ja-JP__normal+stamp-1st-edition"
        )
        let unlimited = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "web1", number: "032",
            language: .japanese, variantID: "web1-032_ja-JP"
        )
        #expect((first.front?.absoluteString) == "https://pcg-search.com/img/web/web0032.png")
        #expect((unlimited.front) == nil)
    }

    @Test
    func testBrandingIndexIsExactAndProviderBounded() {
        let urls = RecoveredCatalogArtwork.brandingURLs(set: "me01", language: CardLanguage(identifier: "de-DE"))
        #expect(!(urls.isEmpty))
        #expect(urls.allSatisfy { $0.scheme == "https" && $0.host == "www.pokemon.com" })
        #expect(RecoveredCatalogArtwork.brandingURLs(set: "invalid-synthetic", language: .appDefault).isEmpty)
    }
}
