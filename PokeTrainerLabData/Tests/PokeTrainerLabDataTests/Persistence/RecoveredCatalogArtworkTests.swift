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
    func testVerifiedEnglishEditionScanWinsOverLocalizedBaseButNotSiblingVariants() throws {
        let local = try #require(URL(string: "https://assets.tcgdex.net/it/sv/sv08/050/high.webp"))
        let stamp = try #require(URL(string: "https://media.pokumon.com/card-images/special-print-20261209/0510.webp"))
        let variant = "sv08-050_it-IT__normal+stamp-horizons"
        let exact = RecoveredCatalogArtwork.images(
            upstream: local, provider: .tcgDex, set: "sv08", number: "050",
            language: .italian, variantID: variant, foil: local, etch: local
        )
        #expect(exact.frontCandidates == [stamp])
        #expect(exact.artworkLanguage == .english)
        #expect(exact.foil == nil)
        #expect(exact.etch == nil)
        let reopened = RecoveredCatalogArtwork.images(
            upstream: exact.front, provider: .tcgDex, set: "sv08", number: "050",
            language: .italian, variantID: variant
        )
        #expect(reopened == exact)
        let english = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "sv08", number: "50",
            language: .english, variantID: "sv08-050_en-US__normal+stamp-horizons"
        )
        #expect(english.front == stamp)
        #expect(english.artworkLanguage == .english)

        for sibling in ["sv08-050_it-IT", "sv08-050_it-IT__reverse", "sv08-050_it-IT__normal+stamp-other"] {
            let other = RecoveredCatalogArtwork.images(
                upstream: local, provider: .tcgDex, set: "sv08", number: "050",
                language: .italian, variantID: sibling
            )
            #expect(!other.frontCandidates.contains(stamp))
            #expect(other.artworkLanguage != .english)
        }
        let wrongNumber = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "sv08", number: "051",
            language: .italian, variantID: variant
        )
        #expect(!wrongNumber.frontCandidates.contains(stamp))
        let japanese = RecoveredCatalogArtwork.images(
            upstream: nil, provider: .tcgDex, set: "sv08", number: "050",
            language: .japanese, variantID: "sv08-050_ja-JP__normal+stamp-horizons"
        )
        #expect(!japanese.frontCandidates.contains(stamp))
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

    @Test(arguments: [
        ("M6a", "a1cedead1e16095bea12f375531cf3cb.avif"),
        ("M6", "564d12db1ef2cccbfc67f1f38df41dd5.avif"),
        ("M5", "123e34ad1db8bffdbfe18c8b93971e1c.avif"),
        ("BW1a", "ccd84b7e3ede9701692b7eb694c30f88.avif"),
        ("BW1b", "7dc07205bdbb2521b2ad6c8abc2711d2.avif"),
        ("XY8b", "79e33c1a3d08b4834c1af76c38689a66.avif")
    ])
    func testJapaneseSetUsesExactWordmarkBeforeSymbolAndPackaging(code: String, filename: String) throws {
        let set = CardSet(id: code, code: code, name: code, abbreviation: code,
                          language: .japanese, recordsCount: 1, seriesID: "M", sortOrder: 0)
        let restored = RecordMappers.domain(from: RecordMappers.record(from: set))
        #expect(restored.brandingURLCandidates.first?.host == "img.cardcorpus.com")
        #expect(restored.brandingURLCandidates.first?.lastPathComponent == filename)
        #expect(restored.brandingURLCandidates.contains { $0.host == "www.pokemon-card.com" })
        #expect(RecoveredCatalogArtwork.brandingURLs(set: code, language: .appDefault).isEmpty)
    }

    @Test(arguments: [
        ("sv05", "TEF", "https://img.cardcorpus.com/s1/240/32367cf8c6eeae4210748962218036da.avif"),
        ("sv09", "JTG", "https://assets.tcgdex.net/it/sv/sv09/logo.webp")
    ])
    func testVerifiedTransparentSetLogoPrecedesOpaquePublisherFallback(code: String, abbreviation: String, expectedURL: String) {
        let set = CardSet(id: code, code: code, name: code, abbreviation: abbreviation,
                          language: .italian, recordsCount: 1,
                          logoURL: "https://assets.tcgdex.net/it/sv/\(code)/logo.webp", seriesID: "sv", sortOrder: 0)
        // Persisted rows must pick up the corrected bundle overlay without resetting SQLite or downloading metadata.
        let restored = RecordMappers.domain(from: RecordMappers.record(from: set))
        #expect(restored.brandingURLCandidates.first?.absoluteString == expectedURL)
        #expect(restored.brandingURLCandidates.contains { $0.host == "www.pokemon.com" })
        #expect(!RecoveredCatalogArtwork.brandingURLs(set: code, language: .english).contains { $0.absoluteString == expectedURL })
    }

    @Test
    func testAmbiguousSourceSetDoesNotInheritTripletBeatBranding() {
        #expect(RecoveredCatalogArtwork.brandingURLs(set: "CS1a", language: .japanese).isEmpty)
    }

    @Test
    func testBrandingIndexIsExactAndProviderBounded() {
        let urls = RecoveredCatalogArtwork.brandingURLs(set: "me01", language: CardLanguage(identifier: "de-DE"))
        #expect(!(urls.isEmpty))
        #expect(urls.allSatisfy { $0.scheme == "https" && $0.host == "www.pokemon.com" })
        #expect(RecoveredCatalogArtwork.brandingURLs(set: "invalid-synthetic", language: .appDefault).isEmpty)
    }
}
