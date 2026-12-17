import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class CatalogHealthUseCaseTests: XCTestCase {
    func testReportFindsDuplicatesMissingDexAndOrphans() {
        let withDex = TestCardFactory.make(.init(id: "a-1", dexIDs: [1]))
        let withoutDex = TestCardFactory.make(.init(id: "a-2", name: "Ivysaur"))
        let report = CatalogHealthUseCase().execute(.init(
            cards: [withDex, withDex, withoutDex],
            ownerships: [
                CardOwnership(variantID: "a-1", copiesCount: 2),
                CardOwnership(variantID: "a-1", copiesCount: 5),
                CardOwnership(variantID: "gone-1", copiesCount: 1)
            ]
        ))
        XCTAssertEqual(report.duplicateCardIDs, ["a-1"])
        XCTAssertEqual(report.pokemonCardsWithoutDexID, 1)
        XCTAssertEqual(report.duplicateOwnershipIDs, ["a-1"])
        XCTAssertEqual(report.orphanOwnershipIDs, ["gone-1"])
        XCTAssertEqual(report.ownedCopiesTotal, 8)
        XCTAssertFalse(report.isHealthy)
    }

    func testRepairPlanMergesDuplicatesAndDeletesOrphansOnly() {
        let card = TestCardFactory.make(.init(id: "a-1", dexIDs: [1]))
        let plan = OwnershipRepairUseCase().plan(
            cards: [card],
            ownerships: [
                CardOwnership(variantID: "a-1", copiesCount: 2),
                CardOwnership(variantID: "a-1", copiesCount: 5),
                CardOwnership(variantID: "gone-1", copiesCount: 1)
            ]
        )
        XCTAssertEqual(plan.saves.map(\.copiesCount), [5])
        XCTAssertEqual(plan.deletions, ["gone-1"])
    }

    func testHealthyCatalogNeedsNoRepair() {
        let card = TestCardFactory.make(.init(id: "a-1", dexIDs: [1]))
        let ownerships = [CardOwnership(variantID: "a-1", copiesCount: 1)]
        let report = CatalogHealthUseCase().execute(.init(cards: [card], ownerships: ownerships))
        XCTAssertTrue(report.isHealthy)
        XCTAssertTrue(OwnershipRepairUseCase().plan(cards: [card], ownerships: ownerships).isEmpty)
    }
}
