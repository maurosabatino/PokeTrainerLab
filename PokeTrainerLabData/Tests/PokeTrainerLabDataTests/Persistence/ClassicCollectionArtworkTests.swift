import Foundation
import GRDB
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class ClassicCollectionArtworkTests: XCTestCase {
    private let italian = CardLanguage(identifier: "it-IT")

    func testUsesOfficialCatalogNumbersWithoutLeadingZerosAndCorrectLanguage() throws {
        for number in 1...30 {
            let collector = String(format: "%03d", number)
            let italianImage = try XCTUnwrap(ClassicCollectionArtwork.frontURL(
                nil, provider: .tcgDex, setCode: "30th-c", collectorNumber: collector, language: italian
            ))
            XCTAssertEqual(italianImage.host, "www.pokemon.com")
            XCTAssertEqual(italianImage.path, "/static-assets/content-assets/cms2-it-it/img/cards/web/30TH-C/30TH-C_IT_\(number).png")
        }
        let english = ClassicCollectionArtwork.frontURL(
            nil, provider: .tcgDex, setCode: "30th-c", collectorNumber: "018", language: .english
        )
        XCTAssertEqual(english?.path, "/static-assets/content-assets/cms2/img/cards/web/30TH-C/30TH-C_EN_18.png")
    }

    func testNeverOverridesExplicitLocalizedArtOrOtherSets() throws {
        let provided = try XCTUnwrap(URL(string: "https://assets.tcgdex.net/it/me/30th-c/001/high.webp"))
        XCTAssertEqual(ClassicCollectionArtwork.frontURL(
            provided, provider: .tcgDex, setCode: "30th-c", collectorNumber: "001", language: italian
        ), provided)
        XCTAssertNil(ClassicCollectionArtwork.frontURL(
            nil, provider: .tcgDex, setCode: "30th", collectorNumber: "001", language: italian
        ))
        XCTAssertNil(ClassicCollectionArtwork.frontURL(
            nil, provider: .tcgDex, setCode: "30th-c", collectorNumber: "031", language: italian
        ))
        XCTAssertNil(ClassicCollectionArtwork.frontURL(
            nil, provider: .malie, setCode: "30th-c", collectorNumber: "001", language: italian
        ))
    }

    func testAlreadySyncedCatalogRepairsBothFullCardAndThumbnailRecord() async throws {
        let json = """
            {"id":"30th-c-001","localId":"001","name":"Charizard","category":"Pokemon",
             "set":{"id":"30th-c","name":"Classic Collection"}}
            """
        let dto = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
        let mapped = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto, language: italian,
            fallbackSetCode: "30th-c", fallbackSetAbbreviation: "30C"
        ))
        XCTAssertEqual(mapped.images.front?.lastPathComponent, "30TH-C_IT_1.png")
        let database = try AppDatabase.inMemory()
        let oldRecord = RecordMappers.record(from: mapped)
        try await database.dbWriter.write { db in
            var stale = oldRecord
            stale.imageFront = "https://assets.tcgdex.net/en/me/30th-c/001/high.webp"
            try stale.insert(db)
        }
        let detail = try await database.cardRepository.card(id: mapped.id, language: italian)
        let thumbnails = try await database.cardRepository.cardSummaries(language: italian)
        XCTAssertEqual(detail.images.front, mapped.images.front)
        XCTAssertEqual(thumbnails.first?.images.front, mapped.images.front)
        XCTAssertEqual(detail.identity, mapped.identity)
    }
}
