import XCTest
@testable import PokeTrainerLabDomain

final class CatalogAuditTests: XCTestCase {
    func testStatusDistinguishesUnavailableProviderAndGenuineMissingArtwork() {
        XCTAssertEqual(CatalogAuditReport.artworkStatus(attempts: [.missing, .inconclusive]), .inconclusive)
        XCTAssertEqual(CatalogAuditReport.artworkStatus(attempts: [.missing, .available]), .available)
        XCTAssertEqual(CatalogAuditReport.artworkStatus(attempts: [.missing, .missing]), .missing)
        XCTAssertEqual(CatalogAuditReport.artworkStatus(attempts: [.invalidImage, .missing]), .invalidImage)
        XCTAssertEqual(CatalogAuditReport.artworkStatus(attempts: []), .missingReference)
    }

    func testStructuralCountsDoNotConfuseFinishRowsWithCollectorPositions() {
        let normal = TestCardFactory.make(.init(id: "first", setCode: "sv01", collectorNumberNumerator: "001"))
        let reverse = TestCardFactory.make(.init(id: "second", setCode: "sv01", collectorNumberNumerator: "1",
                                                foil: CardFoil(type: "reverse")))
        let populated = CardSet(id: "sv01", code: "sv01", name: "Fixture", abbreviation: "SVI", language: .english,
                                recordsCount: 2, totalCount: 2, seriesID: "sv", sortOrder: 0)
        let empty = CardSet(id: "other", code: "other", name: "Other", abbreviation: "O", language: .english,
                            recordsCount: 10, seriesID: "sv", sortOrder: 1)
        let report = CatalogAuditReport(cards: [CardSummary(card: normal), CardSummary(card: reverse)],
                                        sets: [populated, empty], ownership: [CardOwnership(variantID: "first", copiesCount: 4)])
        XCTAssertEqual(report.sets.first(where: { $0.code == "sv01" })?.printings, 1)
        XCTAssertEqual(report.sets.first(where: { $0.code == "sv01" })?.variants, 2)
        XCTAssertEqual(report.sets.first(where: { $0.code == "other" })?.printings, 0)
        XCTAssertEqual(report.ownedCopies, 4)
        XCTAssertEqual(report.assets.filter { $0.kind == "card" }.count, 2)
        XCTAssertTrue(report.assets.filter { $0.kind == "card" }.allSatisfy { $0.status == .missingReference })
    }
}
