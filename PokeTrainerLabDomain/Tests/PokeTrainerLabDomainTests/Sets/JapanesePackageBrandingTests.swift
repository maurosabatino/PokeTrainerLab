import PokeTrainerLabDomain
import Foundation
import Testing

@Suite(.serialized)
final class JapanesePackageBrandingTests {
    @Test
    func testExactPackageArtFillsOnlyJapaneseSetBranding() {
        let cases = [
            ("MF", "thumb_16471c73.webp"), ("M6a", "m6a_pillow_4f272152.webp"),
            ("M6", "product_pack-f5i4dgqs.png"), ("M5", "product_pack-fid5o1xq.png")
        ]
        for (code, filename) in cases {
            let set = fixture(code: code, language: .japanese)
            #expect((set.officialJapanesePackageURL?.lastPathComponent) == filename)
            #expect((set.brandingURLCandidates) == ([set.officialJapanesePackageURL].compactMap { $0 }))
            #expect((fixture(code: code, language: .appDefault).officialJapanesePackageURL) == nil)
        }
        #expect((fixture(code: "M4", language: .japanese).officialJapanesePackageURL) == nil)
    }

    @Test
    func testPublisherPackDoesNotReplaceAnAvailableUpstreamLogo() {
        let realLogo = "https://assets.tcgdex.net/ja/m/M6/logo.webp"
        let set = fixture(code: "M6", language: .japanese, logo: realLogo)
        #expect((set.brandingURLCandidates.first?.absoluteString) == realLogo)
        #expect((set.brandingURLCandidates.last) == (set.officialJapanesePackageURL))
    }

    private func fixture(code: String, language: CardLanguage, logo: String? = nil) -> CardSet {
        CardSet(
            id: code, code: code, name: code, abbreviation: code, language: language, recordsCount: 1,
            logoURL: logo, seriesID: "M", sortOrder: 0
        )
    }
}
