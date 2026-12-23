import XCTest
@testable import PokeTrainerLabData

final class BundledPocketCatalogRepositoryTests: XCTestCase {
    func testCompleteVersionedRosterHasDistinctDigitalIdentities() async throws {
        let catalog = try await BundledPocketCatalogRepository().catalog()
        XCTAssertEqual(catalog.schemaVersion, 1)
        XCTAssertEqual(catalog.sets.count, 28)
        XCTAssertEqual(catalog.sets.reduce(0) { $0 + $1.cards.count }, 4723)
        XCTAssertEqual(Set(catalog.sets.map(\.code)).count, 28)
        for set in catalog.sets {
            XCTAssertEqual(Set(set.cards.map(\.number)).count, set.cards.count, set.code)
            XCTAssertEqual(set.cards.map(\.number), set.cards.map(\.number).sorted(), set.code)
            XCTAssertTrue(set.cards.allSatisfy { !$0.imageCandidates.isEmpty }, set.code)
        }
        let c2 = try XCTUnwrap(catalog.sets.first { $0.code == "C2" })
        XCTAssertEqual(c2.cards.map(\.number), Array(1...132))
        XCTAssertEqual(c2.cards.first?.englishName, "Oddish")
        XCTAssertEqual(c2.cards.last?.englishName, "Jirachi")
        XCTAssertNil(c2.cards.first?.localizedImage)
        XCTAssertEqual(c2.cards.first?.englishImage?.host, "cdn.pokemon-tcg.exchange")
        XCTAssertEqual(catalog.sets.first { $0.code == "P-C" }?.cards.count, 27)
    }
}
