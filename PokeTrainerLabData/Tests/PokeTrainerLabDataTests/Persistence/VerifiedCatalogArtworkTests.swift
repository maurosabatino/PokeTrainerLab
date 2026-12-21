import Foundation
import GRDB
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class VerifiedCatalogArtworkTests: XCTestCase {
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
            XCTAssertEqual(art(set: set, number: number)?.lastPathComponent, expected, "\(set) \(number)")
        }
    }

    func testResolvesAll49MFRecordsAndPreservesUnverifiedVariants() {
        for number in (1...44).map(String.init) + ["DAR", "FIR", "GRA", "LIG", "PSY"] {
            XCTAssertNotNil(art(set: "MF", number: number), number)
        }
        XCTAssertNil(art(set: "MF", number: "045"))
        XCTAssertEqual(art(set: "M6a", number: "151")?.fragment, "ptl-m6a-151")
        XCTAssertEqual(art(set: "M6a", number: "152")?.fragment, "ptl-m6a-152")
        XCTAssertNil(art(set: "M6a", number: "G")) // no verified distinct RGB artwork
        XCTAssertNil(art(set: "MF", number: "4294967297"))
        XCTAssertNil(art(set: "MF", number: "014", language: .appDefault))
        XCTAssertNil(art(set: "2016xy", number: "5", language: .appDefault))
        XCTAssertNil(art(set: "MF", number: "014", provider: .malie))
        let provided = URL(string: "https://assets.tcgdex.net/ja/m/MF/014/high.webp")
        XCTAssertEqual(
            VerifiedCatalogArtwork.frontURL(
                provided, provider: .tcgDex, setCode: "MF", collectorNumber: "014", language: .japanese
            ),
            provided
        )
    }

    func testOnlyExactJapaneseRGBMewPrintingsUseTheirCatalogAssets() throws {
        for (color, asset) in [("B", "M6a_BLUE_w.jpg"), ("G", "M6a_GREEN_w.jpg"), ("R", "M6a_RED_w2.jpg")] {
            let url = try XCTUnwrap(art(set: "M6a", number: color))
            XCTAssertEqual(url.lastPathComponent, asset)
            XCTAssertEqual(url.host, "static.mycalinks.io")
            XCTAssertEqual(url, art(set: "M6a", number: "\(color)/RGB"))
            XCTAssertNil(art(set: "M6", number: color))
            XCTAssertNil(art(set: "M6a", number: color, language: .english))
        }
        XCTAssertNil(art(set: "M6a", number: "RGB"))
    }

    func testReferencedJapaneseSetsCoverEveryPublishedCatalogID() {
        let m5 = (1...118).map { String($0) }
        let m6 = (1...113).map { String($0) }
        let specials = ["B", "DAR", "FIG", "FIR", "G", "GRA", "LIG", "MET", "PSY", "R", "WAT"]
        let m6a = (1...165).map { String($0) } + specials
        let expected: [(String, [String])] = [("M5", m5), ("M6", m6), ("M6a", m6a)]
        for (set, numbers) in expected {
            let urls = numbers.compactMap { art(set: set, number: $0) }
            XCTAssertEqual(urls.count, numbers.count, set)
            XCTAssertEqual(Set(urls).count, numbers.count, set)
        }
    }

    func testMissingItalianMcDonaldsScansDoNotSubstituteEnglish() throws {
        for (set, number) in [("2016xy", "005"), ("2021swsh", "18")] {
            let english = try XCTUnwrap(URL(string: "https://assets.tcgdex.net/en/mc/\(set)/\(number)/high.webp"))
            let italian = try XCTUnwrap(URL(string: "https://assets.tcgdex.net/it/mc/\(set)/\(number)/high.webp"))
            XCTAssertNil(VerifiedCatalogArtwork.frontURL(
                english, provider: .tcgDex, setCode: set, collectorNumber: number, language: .appDefault
            ))
            XCTAssertEqual(VerifiedCatalogArtwork.frontURL(
                italian, provider: .tcgDex, setCode: set, collectorNumber: number, language: .appDefault
            ), italian)
            XCTAssertEqual(VerifiedCatalogArtwork.frontURL(
                english, provider: .tcgDex, setCode: set, collectorNumber: number, language: .english
            ), english)
            XCTAssertEqual(VerifiedCatalogArtwork.frontURL(
                english, provider: .tcgDex, setCode: set, collectorNumber: "007", language: .appDefault
            ), english)
        }
    }

    func testOlderJapaneseCatalogPicksUpArtworkOnDetailAndSummaryRead() async throws {
        let json = """
            {"id":"MF-014","localId":"014","name":"エーフィex","category":"ポケモン",
             "set":{"id":"MF","name":"30th CELEBRATION プレミアムデッキセット"}}
            """
        let dto = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
        let mapped = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto, language: .japanese,
            fallbackSetCode: "MF", fallbackSetAbbreviation: "MF"
        ))
        XCTAssertEqual(mapped.images.front?.lastPathComponent, "050577_P_EFUIIEKKUSU.jpg")

        let database = try AppDatabase.inMemory()
        let oldRecord = RecordMappers.record(from: mapped)
        try await database.dbWriter.write { db in
            var stale = oldRecord
            stale.imageFront = nil
            try stale.insert(db)
        }
        let detail = try await database.cardRepository.card(id: mapped.id, language: .japanese)
        let summaries = try await database.cardRepository.cardSummaries(language: .japanese)
        XCTAssertEqual(detail.images.front, mapped.images.front)
        XCTAssertEqual(summaries.first?.images.front, mapped.images.front)
        XCTAssertEqual(detail.identity, mapped.identity)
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
