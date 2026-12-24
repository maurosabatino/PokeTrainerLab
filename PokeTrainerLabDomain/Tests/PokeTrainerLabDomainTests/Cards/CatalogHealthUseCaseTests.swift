import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class CatalogHealthUseCaseTests {
    @Test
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
        #expect((report.duplicateCardIDs) == ["a-1"])
        #expect((report.pokemonCardsWithoutDexID) == 1)
        #expect((report.duplicateOwnershipIDs) == ["a-1"])
        #expect((report.orphanOwnershipIDs) == ["gone-1"])
        #expect((report.ownedCopiesTotal) == 8)
        #expect(!(report.isHealthy))
    }

    @Test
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
        #expect((plan.saves.map(\.copiesCount)) == [5])
        #expect((plan.deletions) == ["gone-1"])
    }

    @Test
    func testHealthyCatalogNeedsNoRepair() {
        let card = TestCardFactory.make(.init(id: "a-1", dexIDs: [1]))
        let ownerships = [CardOwnership(variantID: "a-1", copiesCount: 1)]
        let report = CatalogHealthUseCase().execute(.init(cards: [card], ownerships: ownerships))
        #expect(report.isHealthy)
        #expect(OwnershipRepairUseCase().plan(cards: [card], ownerships: ownerships).isEmpty)
    }
}
