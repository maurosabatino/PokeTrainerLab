import Foundation
import GRDB
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class VerifiedCatalogArtworkTests {
    @Test
    func testUsesExactPublisherArtworkForJapaneseSetAndNumber() {
        let cases = [
            ("MF", "014", "050577_P_EFUIIEKKUSU.jpg"),
            ("MF", "43", "050593_P_EFUIIEKKUSU.jpg"),
            ("MF", "DAR", "050612_E_KIHONAKUENERUGI.jpg"),
            ("M5", "046", "m5-046h2n3b.png"),
            ("M6", "058", "m6-058-y8x2s.png"),
            ("M6a", "001", "m6a_001_hc7df7eq.webp"),
            ("M5", "115", "050335_P_MORUPEKOEX.jpg"),
            ("M6", "112", "050553_T_HIGANANOSHINRAI.jpg"),
            ("M6a", "119", "050949_P_JIXYARARANGA.jpg"),
            ("M6a", "156", "050732_P_MSANAITOIEKKUSU.jpg")
        ]
        for (set, number, expected) in cases {
            #expect((art(set: set, number: number)?.lastPathComponent) == expected, Comment(rawValue: "\(set) \(number)"))
        }
    }

    @Test
    func testResolvesAll49MFRecordsAndPreservesUnverifiedVariants() {
        for number in (1...44).map(String.init) + ["DAR", "FIR", "GRA", "LIG", "PSY"] {
            #expect(art(set: "MF", number: number) != nil, Comment(rawValue: number))
        }
        #expect(art(set: "MF", number: "045") == nil)
        #expect((art(set: "M6a", number: "151")?.fragment) == "ptl-m6a-151")
        #expect((art(set: "M6a", number: "152")?.fragment) == "ptl-m6a-152")
        #expect(art(set: "M6a", number: "X") == nil)
        #expect(art(set: "MF", number: "4294967297") == nil)
        #expect(art(set: "MF", number: "014", language: .appDefault) == nil)
        #expect(art(set: "2016xy", number: "5", language: .appDefault) == nil)
        #expect(art(set: "MF", number: "014", provider: .malie) == nil)
        let provided = URL(string: "https://assets.tcgdex.net/ja/m/MF/014/high.webp")
        #expect((VerifiedCatalogArtwork.frontURL(
            provided, provider: .tcgDex, setCode: "MF", collectorNumber: "014", language: .japanese
        )) == provided)
    }

    @Test
    func testOnlyExactJapaneseRGBMewPrintingsUseTheirCatalogAssets() throws {
        for (color, asset) in [("B", "M6a_BLUE_w.jpg"), ("G", "M6a_GREEN_w.jpg"), ("R", "M6a_RED_w2.jpg")] {
            let url = try #require(art(set: "M6a", number: color))
            #expect((url.lastPathComponent) == asset)
            #expect((url.host) == "static.mycalinks.io")
            #expect(url == art(set: "M6a", number: "\(color)/RGB"))
            #expect(art(set: "M6", number: color) == nil)
            #expect(art(set: "M6a", number: color, language: .english) == nil)
        }
        #expect(art(set: "M6a", number: "RGB") == nil)
    }

    @Test
    func testReferencedJapaneseSetsCoverEveryPublishedCatalogID() {
        let m5 = (1...118).map { String($0) }
        let m6 = (1...113).map { String($0) }
        let specials = ["B", "DAR", "FIG", "FIR", "G", "GRA", "LIG", "MET", "PSY", "R", "WAT"]
        let m6a = (1...165).map { String($0) } + specials
        let expected: [(String, [String])] = [("M5", m5), ("M6", m6), ("M6a", m6a)]
        for (set, numbers) in expected {
            let urls = numbers.compactMap { art(set: set, number: $0) }
            #expect((urls.count) == (numbers.count), Comment(rawValue: set))
            #expect((Set(urls).count) == (numbers.count), Comment(rawValue: set))
        }
    }

    @Test
    func testMissingItalianMcDonaldsScansDoNotSubstituteEnglish() throws {
        for (set, number) in [("2016xy", "005"), ("2021swsh", "18")] {
            let english = try #require(URL(string: "https://assets.tcgdex.net/en/mc/\(set)/\(number)/high.webp"))
            let italian = try #require(URL(string: "https://assets.tcgdex.net/it/mc/\(set)/\(number)/high.webp"))
            #expect((VerifiedCatalogArtwork.frontURL(
                english, provider: .tcgDex, setCode: set, collectorNumber: number, language: .appDefault
            )) == nil)
            #expect((VerifiedCatalogArtwork.frontURL(
                italian, provider: .tcgDex, setCode: set, collectorNumber: number, language: .appDefault
            )) == italian)
            #expect((VerifiedCatalogArtwork.frontURL(
                english, provider: .tcgDex, setCode: set, collectorNumber: number, language: .english
            )) == english)
            #expect((VerifiedCatalogArtwork.frontURL(
                english, provider: .tcgDex, setCode: set, collectorNumber: "007", language: .appDefault
            )) == english)
        }
    }

    @Test
    func testOlderJapaneseCatalogPicksUpArtworkOnDetailAndSummaryRead() async throws {
        let json = """
        {"id":"MF-014","localId":"014","name":"エーフィex","category":"ポケモン",
         "set":{"id":"MF","name":"30th CELEBRATION プレミアムデッキセット"}}
        """
        let dto = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
        let mapped = try #require(TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto, language: .japanese,
            fallbackSetCode: "MF", fallbackSetAbbreviation: "MF"
        ))
        #expect((mapped.images.front?.lastPathComponent) == "050577_P_EFUIIEKKUSU.jpg")

        let database = try AppDatabase.inMemory()
        let oldRecord = RecordMappers.record(from: mapped)
        try await database.dbWriter.write { db in
            var stale = oldRecord
            stale.imageFront = nil
            try stale.insert(db)
        }
        let detail = try await database.cardRepository.card(id: mapped.id, language: .japanese)
        let summaries = try await database.cardRepository.cardSummaries(language: .japanese)
        #expect((detail.images.front) == (mapped.images.front))
        #expect((summaries.first?.images.front) == (mapped.images.front))
        #expect((detail.identity) == (mapped.identity))
    }

    private func art(
        set: String, number: String,
        language: CardLanguage = .japanese, provider: CardSourceProvider = .tcgDex
    ) -> URL? {
        VerifiedCatalogArtwork.frontURL(
            nil, provider: provider, setCode: set, collectorNumber: number, language: language
        )
    }
}
