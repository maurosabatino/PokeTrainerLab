import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class ExpansionPresentationTests: XCTestCase {
    func testIndependentGridAndListPreferencesPerSetAndLanguage() throws {
        let suite = "ExpansionPresentationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ExpansionPresentationStore(defaults: defaults)
        let first = fixture("30th", language: .appDefault)
        let other = fixture("me06", language: .appDefault)
        let english = fixture("30th", language: .english)

        var saved = store.load(set: first)
        saved.layout = .binder
        saved.grid.columns = 4
        saved.grid.showName = true
        saved.grid.showNumber = false
        saved.list.showName = false
        saved.list.quickEdit = true
        saved.binder.pocketsPerPage = 12
        store.save(saved, set: first)
        store.savePage(7, set: first)

        XCTAssertEqual(store.load(set: first), saved)
        XCTAssertEqual(store.page(set: first), 7)
        for set in [other, english] {
            XCTAssertEqual(store.load(set: set), ExpansionPresentation())
            XCTAssertEqual(store.page(set: set), 0)
        }
    }

    func testAlbumCoverAndLastPartialPageDoNotConsumeCards() {
        let binder = ExpansionBinderPagination(count: 30, pockets: 9, skipFirstPage: true)
        XCTAssertEqual(binder.pageCount, 5)
        XCTAssertNil(binder.slotIndex(page: 0, pocket: 0))
        XCTAssertEqual(binder.slotIndex(page: 1, pocket: 0), 0)
        XCTAssertEqual(binder.slotIndex(page: 4, pocket: 2), 29)
        XCTAssertNil(binder.slotIndex(page: 4, pocket: 3))
        XCTAssertEqual(binder.page(containing: 29), 4)
    }

    func testAlbumReflowKeepsFirstVisibleCardOnNewPage() {
        let old = ExpansionBinderPagination(count: 161, pockets: 9, skipFirstPage: false)
        let new = ExpansionBinderPagination(count: 161, pockets: 12, skipFirstPage: true)
        let firstCard = 45
        let destination = new.preservingAnchor(from: old, page: 5)
        XCTAssertEqual(destination, new.page(containing: firstCard))
        XCTAssertEqual(ExpansionBinderPagination.normalizedNumber(" TG01 "), "TG1")
        XCTAssertEqual(ExpansionBinderPagination.normalizedNumber("#007a"), "7A")
    }

    private func fixture(_ code: String, language: CardLanguage) -> CardSet {
        CardSet(
            id: code, code: code, name: code, abbreviation: code.uppercased(), language: language,
            recordsCount: 161, totalCount: 161, resourcePath: "", hash: "", seriesID: "me", sortOrder: 1
        )
    }
}
