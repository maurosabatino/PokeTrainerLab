import XCTest
@testable import PokeTrainerLabDomain

final class OwnershipUseCaseTests: XCTestCase {

    func test_increment_createsRowWhenMissing() async throws {
        let repo = InMemoryCardOwnershipRepository()
        let useCase = UpdateCardOwnershipUseCase()
        let updated = try await useCase.increment(variantID: "x1", repository: repo)
        XCTAssertEqual(updated.copiesCount, 1)
        let stored = try await repo.ownership(for: "x1")
        XCTAssertEqual(stored?.copiesCount, 1)
    }

    func test_decrementFromOneDeletesOwnership() async throws {
        let repo = InMemoryCardOwnershipRepository(initial: [
            CardOwnership(variantID: "x1", copiesCount: 1)
        ])
        let useCase = UpdateCardOwnershipUseCase()
        let updated = try await useCase.decrement(variantID: "x1", repository: repo)
        XCTAssertEqual(updated.copiesCount, 0)
        let stored = try await repo.ownership(for: "x1")
        XCTAssertNil(stored)
    }

    func test_decrementWhenMissingDoesNotCreateOwnership() async throws {
        let repo = InMemoryCardOwnershipRepository()
        let useCase = UpdateCardOwnershipUseCase()
        let updated = try await useCase.decrement(variantID: "x1", repository: repo)
        XCTAssertEqual(updated.copiesCount, 0)
        let stored = try await repo.ownership(for: "x1")
        XCTAssertNil(stored)
    }

    func test_decrementFromMultipleCopiesSavesReducedOwnership() async throws {
        let repo = InMemoryCardOwnershipRepository(initial: [
            CardOwnership(variantID: "x1", copiesCount: 3)
        ])
        let useCase = UpdateCardOwnershipUseCase()
        let updated = try await useCase.decrement(variantID: "x1", repository: repo)
        XCTAssertEqual(updated.copiesCount, 2)
        let stored = try await repo.ownership(for: "x1")
        XCTAssertEqual(stored?.copiesCount, 2)
    }

    func test_addCardsToCollection_addsOneCopyEach() async throws {
        let repo = InMemoryCardOwnershipRepository(initial: [
            CardOwnership(variantID: "x1", copiesCount: 1)
        ])
        let useCase = AddCardsToCollectionUseCase()
        try await useCase.execute(variantIDs: ["x1", "x2", "x2"], repository: repo)
        let updated = try await repo.ownerships()
        let byID = Dictionary(uniqueKeysWithValues: updated.map { ($0.variantID, $0) })
        XCTAssertEqual(byID["x1"]?.copiesCount, 2)
        XCTAssertEqual(byID["x2"]?.copiesCount, 1)
    }

    func test_buildCollectionOwnershipSummary_aggregatesOwnedOnly() {
        let summary = BuildCollectionOwnershipSummaryUseCase().execute(ownerships: [
            CardOwnership(variantID: "a", copiesCount: 3),
            CardOwnership(variantID: "b", copiesCount: 0),
            CardOwnership(variantID: "c", copiesCount: 2)
        ])
        XCTAssertEqual(summary.ownedVariantsCount, 2)
        XCTAssertEqual(summary.totalOwnedCopiesCount, 5)
    }

    func test_buildExpansionOwnershipSummary_countsSlotsAndVariants() {
        let card = TestCardFactory.make(.init(id: "v1", name: "X", setCode: "sv10",
                                              collectorNumberFull: "001", collectorNumberNumerator: "001"))
        let set = CardSet(
            id: "sv10", code: "sv10", name: "Test", abbreviation: "TST",
            language: .english, recordsCount: 100, resourcePath: "", hash: "h",
            seriesID: "sv", sortOrder: 0
        )
        let metadata = BuildExpansionMetadataUseCase().execute(set: set, cards: [card])
        let summary = BuildExpansionOwnershipSummaryUseCase().execute(
            set: set, cards: [card], metadata: metadata,
            ownerships: [CardOwnership(variantID: "v1", copiesCount: 1)]
        )
        XCTAssertEqual(summary.ownedRegularSlotsCount, 1)
        XCTAssertEqual(summary.totalRegularSlotsCount, 1)
        XCTAssertEqual(summary.regularCompletionRatio, 1.0)
    }
}
