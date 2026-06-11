import XCTest
@testable import PokeTrainerLab

final class BuildCollectionOwnershipSummaryUseCaseTests: XCTestCase {
    func test_execute_countsOnlyOwnedVariantsAndCopies() {
        let sut = BuildCollectionOwnershipSummaryUseCase()

        let summary = sut.execute(
            ownerships: [
                CardOwnership(
                    variantID: "variant_1",
                    copiesCount: 2
                ),
                CardOwnership(
                    variantID: "variant_2",
                    copiesCount: 1
                ),
                CardOwnership(
                    variantID: "variant_3"
                )
            ]
        )

        XCTAssertEqual(summary.ownedVariantsCount, 2)
        XCTAssertEqual(summary.totalOwnedCopiesCount, 3)
    }
}
