import XCTest
@testable import PokeTrainerLab

final class ExpansionDragSelectionTests: XCTestCase {
    private let ids = ["a", "b", "c", "d", "e"]

    func test_rangeForward() {
        XCTAssertEqual(
            ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "b", currentID: "d"),
            ["b", "c", "d"]
        )
    }

    func test_rangeBackward() {
        XCTAssertEqual(
            ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "d", currentID: "b"),
            ["b", "c", "d"]
        )
    }

    func test_rangeSingleCell() {
        XCTAssertEqual(
            ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "c", currentID: "c"),
            ["c"]
        )
    }

    func test_rangeUnknownIDIsEmpty() {
        XCTAssertTrue(
            ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "x", currentID: "c").isEmpty
        )
        XCTAssertTrue(
            ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "c", currentID: "x").isEmpty
        )
    }
}
