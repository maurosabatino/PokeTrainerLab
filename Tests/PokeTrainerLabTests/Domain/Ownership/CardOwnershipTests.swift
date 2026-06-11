import XCTest
@testable import PokeTrainerLab

final class CardOwnershipTests: XCTestCase {
    func test_isOwned_returnsFalseWhenCopiesCountIsZero() {
        let ownership = CardOwnership(
            variantID: "variant_1"
        )

        XCTAssertFalse(ownership.isOwned)
    }

    func test_isOwned_returnsTrueWhenCopiesCountIsGreaterThanZero() {
        let ownership = CardOwnership(
            variantID: "variant_1",
            copiesCount: 1
        )

        XCTAssertTrue(ownership.isOwned)
    }

    func test_init_clampsNegativeCopiesCountToZero() {
        let ownership = CardOwnership(
            variantID: "variant_1",
            copiesCount: -1
        )

        XCTAssertEqual(ownership.copiesCount, 0)
        XCTAssertFalse(ownership.isOwned)
    }
}
