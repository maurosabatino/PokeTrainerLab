import XCTest
import PokeTrainerLabDesignSystem

final class PTLCollectionLayoutTests: XCTestCase {
    func test_defaultIsListAndToggleRoundTrips() {
        XCTAssertEqual(PTLCollectionLayout(rawValue: "list"), .list)
        XCTAssertEqual(PTLCollectionLayout.list.toggled, .grid)
        XCTAssertEqual(PTLCollectionLayout.grid.toggled, .list)
        XCTAssertNil(PTLCollectionLayout(rawValue: "unknown"))
    }

    func test_gridIsThreeColumns() {
        XCTAssertEqual(PTLCollectionLayout.gridColumns.count, 3)
    }

    func test_storageKeyIsPerScreen() {
        XCTAssertNotEqual(
            PTLCollectionLayout.storageKey(screenID: "search"),
            PTLCollectionLayout.storageKey(screenID: "decks")
        )
        XCTAssertEqual(PTLCollectionLayout.storageKey(screenID: "search"), "ptl.layout.search")
    }
}
