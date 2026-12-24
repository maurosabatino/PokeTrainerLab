import Foundation
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class ExpansionDragSelectionTests {
    private let ids = ["a", "b", "c", "d", "e"]

    @Test
    func test_rangeForward() {
        #expect((ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "b", currentID: "d")) == ["b", "c", "d"])
    }

    @Test
    func test_rangeBackward() {
        #expect((ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "d", currentID: "b")) == ["b", "c", "d"])
    }

    @Test
    func test_rangeSingleCell() {
        #expect((ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "c", currentID: "c")) == ["c"])
    }

    @Test
    func test_rangeUnknownIDIsEmpty() {
        #expect(ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "x", currentID: "c").isEmpty)
        #expect(ExpansionDragSelection.rangeIDs(orderedIDs: ids, anchorID: "c", currentID: "x").isEmpty)
    }
}
