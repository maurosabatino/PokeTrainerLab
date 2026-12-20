import XCTest
@testable import PokeTrainerLabDomain

final class JapaneseSetNamesTests: XCTestCase {
    private func makeSet(
        code: String, name: String, language: CardLanguage, seriesID: String,
        logoURL: String? = nil, symbolURL: String? = nil
    ) -> CardSet {
        CardSet(
            id: "\(code)_\(language.identifier)", code: code, name: name,
            abbreviation: code.uppercased(), language: language,
            recordsCount: 100, logoURL: logoURL, symbolURL: symbolURL,
            seriesID: seriesID, sortOrder: 0
        )
    }

    func test_japaneseSet_displayNameEnglish_secondaryJapanese() {
        let set = makeSet(code: "SV1V", name: "バイオレットex", language: .japanese, seriesID: "SV")
        XCTAssertEqual(set.displayName, "Violet ex")
        XCTAssertEqual(set.secondaryName, "バイオレットex")
    }

    func test_unmappedJapaneseSet_fallsBackToCodeAndName() {
        let set = makeSet(code: "CS1a", name: "トリプレットビート", language: .japanese, seriesID: "SV")
        XCTAssertEqual(set.displayName, "CS1a · トリプレットビート")
    }

    func test_internationalSet_nameUntouched() {
        let set = makeSet(code: "sv01", name: "Scarlatto e Violetto", language: .appDefault, seriesID: "sv")
        XCTAssertEqual(set.displayName, "Scarlatto e Violetto")
        XCTAssertNil(set.secondaryName)
    }

    func test_japaneseSeriesEnglishName() {
        let series = Series(
            id: "SV", name: "ポケモンカードゲーム スカーレット&バイオレット", numberOfSet: 20, sortOrder: 0
        )
        XCTAssertEqual(series.japaneseEnglishName, "Scarlet & Violet")
    }

    func test_japaneseSetWithoutBranding_getsSeriesLogoOnly() {
        let set = makeSet(code: "SV2P", name: "スノーハザード", language: .japanese, seriesID: "SV")
        XCTAssertEqual(
            set.brandingURLCandidates.map(\.absoluteString),
            ["https://assets.tcgdex.net/en/sv/sv01/logo.webp"]
        )
    }

    func test_promoAndEnergyWithoutBranding_getSeriesLogo() {
        for code in ["svp", "sve"] {
            let set = makeSet(code: code, name: code, language: .appDefault, seriesID: "sv")
            XCTAssertEqual(
                set.brandingURLCandidates.map(\.absoluteString),
                ["https://assets.tcgdex.net/en/sv/sv01/logo.webp"], code
            )
        }
    }

    func test_deltaReign_seriesLogoIsLastCandidate() {
        let set = makeSet(code: "me06", name: "Dominio Delta", language: .appDefault, seriesID: "me")
        XCTAssertEqual(
            set.brandingURLCandidates.last?.absoluteString,
            "https://assets.tcgdex.net/en/me/me01/logo.webp"
        )
    }

    func test_ownLogoStillWinsOverSeriesFallback() {
        let set = makeSet(
            code: "sv03", name: "Ossidiana Infuocata", language: .appDefault, seriesID: "sv",
            logoURL: "https://assets.tcgdex.net/it/sv/sv03/logo.webp"
        )
        XCTAssertEqual(
            set.brandingURLCandidates.first?.absoluteString,
            "https://assets.tcgdex.net/it/sv/sv03/logo.webp"
        )
    }
}
