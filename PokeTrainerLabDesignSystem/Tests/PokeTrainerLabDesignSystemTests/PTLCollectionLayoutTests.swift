import Foundation
import Testing
import PokeTrainerLabDesignSystem

@Suite(.serialized)
final class PTLCollectionLayoutTests {
    @Test
    func test_defaultIsListAndToggleRoundTrips() {
        #expect(PTLCollectionLayout(rawValue: "list") == .list)
        #expect((PTLCollectionLayout.list.toggled) == .grid)
        #expect((PTLCollectionLayout.grid.toggled) == .list)
        #expect(PTLCollectionLayout(rawValue: "unknown") == nil)
    }

    @Test
    func test_gridIsThreeColumns() {
        #expect((PTLCollectionLayout.gridColumns.count) == 3)
    }

    /// Slice I: the mosaic is artwork-first, so every grid token is
    /// tighter than the spacing it replaced and all call sites share
    /// the same geometry through `PTLCardGridLayout`.
    @Test
    func test_cardGridTokensAreArtworkFirst() {
        #expect((PTLCardGridLayout.columnCount) == 3)
        #expect((PTLCardGridLayout.columns.count) == (PTLCardGridLayout.columnCount))
        #expect((PTLCollectionLayout.gridColumns.map(\.spacing)) == (PTLCardGridLayout.columns.map(\.spacing)))
        #expect((PTLCardGridLayout.columns.first?.spacing) == (PTLCardGridLayout.columnSpacing))
        // Tighter than the previous 12pt gutters / 16pt screen margin.
        #expect((PTLCardGridLayout.columnSpacing) < 12)
        #expect((PTLCardGridLayout.rowSpacing) < 12)
        #expect((PTLCardGridLayout.screenInset) < 16)
        #expect((PTLCardGridLayout.infoOverlayInset) < (PTLCardGridLayout.screenInset))
        // Normalized cell height comes from the card aspect ratio.
        #expect(isApproximatelyEqual(PTLCardGridLayout.artworkAspectRatio, 0.716, accuracy: 0.001))
        #expect((PTLCardGridLayout.nameLineLimit) == 2)
        #expect((PTLCardGridLayout.metadataLineLimit) == 1)
    }

    @Test
    func test_storageKeyIsPerScreen() {
        #expect((PTLCollectionLayout.storageKey(screenID: "search")) != (PTLCollectionLayout.storageKey(screenID: "decks")))
        #expect((PTLCollectionLayout.storageKey(screenID: "search")) == "ptl.layout.search")
    }
}
