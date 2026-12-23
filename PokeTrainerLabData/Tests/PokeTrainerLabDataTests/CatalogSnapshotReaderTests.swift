import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class CatalogSnapshotReaderTests: XCTestCase {
    func testReadCompatibleSetAndQuarantineOrphan() throws {
        let reader = try CatalogSnapshotReader.bundled()
        let contents = try XCTUnwrap(reader.readSet(code: "me06", language: CardLanguage(identifier: "it-IT")))
        XCTAssertFalse(contents.cards.isEmpty)
        XCTAssertEqual(contents.set.code, "me06")
        XCTAssertTrue(contents.cards.allSatisfy { $0.language.identifier == "it-IT" && $0.setCode == "me06" })
        XCTAssertNotNil(contents.cards.first { $0.images.front != nil })
        XCTAssertNil(try reader.readSet(code: "ex7", language: CardLanguage(identifier: "it-IT")))
        XCTAssertFalse(try reader.readSeries().isEmpty)
    }

    func testHistoricalFairyTypeAndAttackSurviveSnapshotMapping() throws {
        let reader = try CatalogSnapshotReader.bundled()
        let contents = try XCTUnwrap(reader.readSet(code: "SM8b", language: CardLanguage(identifier: "ja-JP")))
        XCTAssertTrue(contents.cards.contains { $0.pokemonDetails?.types.contains(.fairy) == true })
        XCTAssertTrue(contents.cards.contains { card in
            card.rules.contains { rule in
                guard case let .attack(attack) = rule else { return false }
                return attack.cost.contains(.fairy)
            }
        })
        XCTAssertFalse(reader.manifest.completeGlobalCatalog)
    }
}
