import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class DeckImportURLTests: XCTestCase {
    private struct StubFetcher: DecklistURLFetcher {
        let result: Result<String, DecklistURLFetchError>

        func fetchText(from url: URL) async throws -> String {
            try result.get()
        }
    }

    private struct ProfileStub: UserProfileRepository {
        func load() -> UserProfile { .default }
        func save(_ profile: UserProfile) {}
    }

    @MainActor
    private func makeModel(fetcher: StubFetcher) throws -> DeckImportViewModel {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let database = try AppDatabase.inMemory()
        return DeckImportViewModel(
            cardRepository: database.cardRepository,
            deckRepository: FileDeckRepository(fileURL: directory.appendingPathComponent("decks.json")),
            userProfileRepository: ProfileStub(),
            decklistURLFetcher: fetcher
        )
    }

    @MainActor
    func testFetchFillsImportTextFromHTMLPreBlock() async throws {
        let html = "<html><body><pre>4 Dreepy TWM 128\n2 Boss's Orders MEG 172</pre></body></html>"
        let model = try makeModel(fetcher: StubFetcher(result: .success(html)))
        model.urlText = "https://example.com/deck"
        await model.fetchDecklistFromURL()
        XCTAssertNil(model.urlError)
        XCTAssertTrue(model.importText.contains("4 Dreepy TWM 128"))
    }

    @MainActor
    func testFetchReportsNoDecklistHonestly() async throws {
        let model = try makeModel(fetcher: StubFetcher(result: .success("<html><body>JS app</body></html>")))
        model.urlText = "https://example.com/deck"
        await model.fetchDecklistFromURL()
        XCTAssertEqual(model.urlError, L10n.Decks.Import.urlNoDecklist)
        XCTAssertTrue(model.importText.isEmpty)
    }

    @MainActor
    func testFetchReportsHTTPError() async throws {
        let model = try makeModel(fetcher: StubFetcher(result: .failure(.httpStatus(404))))
        model.urlText = "https://example.com/missing"
        await model.fetchDecklistFromURL()
        XCTAssertEqual(model.urlError, L10n.Decks.Import.urlHTTPError(404))
    }

    @MainActor
    func testFetchRejectsInvalidURLWithoutFetching() async throws {
        let model = try makeModel(fetcher: StubFetcher(result: .success("4 Dreepy TWM 128")))
        model.urlText = "not a url"
        await model.fetchDecklistFromURL()
        XCTAssertEqual(model.urlError, L10n.Decks.Import.urlInvalid)
    }
}
