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

    /// Slice I: the mosaic is artwork-first, so every grid token is
    /// tighter than the spacing it replaced and all call sites share
    /// the same geometry through `PTLCardGridLayout`.
    func test_cardGridTokensAreArtworkFirst() {
        XCTAssertEqual(PTLCardGridLayout.columnCount, 3)
        XCTAssertEqual(PTLCardGridLayout.columns.count, PTLCardGridLayout.columnCount)
        XCTAssertEqual(
            PTLCollectionLayout.gridColumns.map(\.spacing),
            PTLCardGridLayout.columns.map(\.spacing)
        )
        XCTAssertEqual(
            PTLCardGridLayout.columns.first?.spacing,
            PTLCardGridLayout.columnSpacing
        )
        // Tighter than the previous 12pt gutters / 16pt screen margin.
        XCTAssertLessThan(PTLCardGridLayout.columnSpacing, 12)
        XCTAssertLessThan(PTLCardGridLayout.rowSpacing, 12)
        XCTAssertLessThan(PTLCardGridLayout.screenInset, 16)
        XCTAssertLessThan(
            PTLCardGridLayout.infoOverlayInset,
            PTLCardGridLayout.screenInset
        )
        // Normalized cell height comes from the card aspect ratio.
        XCTAssertEqual(PTLCardGridLayout.artworkAspectRatio, 0.716, accuracy: 0.001)
        XCTAssertEqual(PTLCardGridLayout.nameLineLimit, 2)
        XCTAssertEqual(PTLCardGridLayout.metadataLineLimit, 1)
    }

    func test_storageKeyIsPerScreen() {
        XCTAssertNotEqual(
            PTLCollectionLayout.storageKey(screenID: "search"),
            PTLCollectionLayout.storageKey(screenID: "decks")
        )
        XCTAssertEqual(PTLCollectionLayout.storageKey(screenID: "search"), "ptl.layout.search")
    }
}
