import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class ExpansionPresentationTests {
    @Test
    func testIndependentGridAndListPreferencesPerSetAndLanguage() throws {
        let suite = "ExpansionPresentationTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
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

        #expect((store.load(set: first)) == saved)
        #expect((store.page(set: first)) == 7)
        for set in [other, english] {
            #expect((store.load(set: set)) == ExpansionPresentation())
            #expect((store.page(set: set)) == 0)
        }
    }

    @Test
    func testGrayscaleDefaultsAndIndependentLayoutPreferences() throws {
        // Pre-feature JSON contains no grayscale preference; saved layout and
        // column settings must survive decoding intact.
        var legacy = ExpansionPresentation()
        legacy.grid.columns = 4
        let data = try JSONEncoder().encode(legacy)
        var restored = try JSONDecoder().decode(ExpansionPresentation.self, from: data)
        #expect(restored.grid.columns == 4)
        #expect(!restored.graysMissingArtwork)
        restored.graysMissingArtwork = true
        restored.layout = .list
        #expect(!restored.graysMissingArtwork)
        restored.graysMissingArtwork = true
        restored.layout = .binder
        #expect(restored.graysMissingArtwork)
        restored.graysMissingArtwork = false
        restored.layout = .grid
        #expect(restored.graysMissingArtwork)
        let saved = try JSONDecoder().decode(ExpansionPresentation.self, from: JSONEncoder().encode(restored))
        #expect(saved == restored)
        #expect(saved.binder.grayMissingArtwork == false)
    }

    @Test(arguments: [true, false])
    func testGrayscaleOnlyForKnownMissingArtwork(enabled: Bool) {
        #expect(!ExpansionPresentation.desaturatesArtwork(enabled: enabled, isOwned: nil))
        #expect(!ExpansionPresentation.desaturatesArtwork(enabled: enabled, isOwned: true))
        #expect(ExpansionPresentation.desaturatesArtwork(enabled: enabled, isOwned: false) == enabled)
    }

    @Test
    func testAlbumCoverAndLastPartialPageDoNotConsumeCards() {
        let binder = ExpansionBinderPagination(count: 30, pockets: 9, skipFirstPage: true)
        #expect((binder.pageCount) == 5)
        #expect((binder.slotIndex(page: 0, pocket: 0)) == nil)
        #expect((binder.slotIndex(page: 1, pocket: 0)) == 0)
        #expect((binder.slotIndex(page: 4, pocket: 2)) == 29)
        #expect((binder.slotIndex(page: 4, pocket: 3)) == nil)
        #expect((binder.page(containing: 29)) == 4)
    }

    @Test
    func testAlbumReflowKeepsFirstVisibleCardOnNewPage() {
        let old = ExpansionBinderPagination(count: 161, pockets: 9, skipFirstPage: false)
        let new = ExpansionBinderPagination(count: 161, pockets: 12, skipFirstPage: true)
        let firstCard = 45
        let destination = new.preservingAnchor(from: old, page: 5)
        #expect(destination == (new.page(containing: firstCard)))
        #expect((ExpansionBinderPagination.normalizedNumber(" TG01 ")) == "TG1")
        #expect((ExpansionBinderPagination.normalizedNumber("#007a")) == "7A")
    }

    private func fixture(_ code: String, language: CardLanguage) -> CardSet {
        CardSet(
            id: code, code: code, name: code, abbreviation: code.uppercased(), language: language,
            recordsCount: 161, totalCount: 161, resourcePath: "", hash: "", seriesID: "me", sortOrder: 1
        )
    }
}
