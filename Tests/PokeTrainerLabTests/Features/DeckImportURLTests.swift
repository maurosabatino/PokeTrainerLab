import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class DeckImportURLTests {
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
    @Test
    func testFetchFillsImportTextFromHTMLPreBlock() async throws {
        let html = "<html><body><pre>4 Dreepy TWM 128\n2 Boss's Orders MEG 172</pre></body></html>"
        let model = try makeModel(fetcher: StubFetcher(result: .success(html)))
        model.urlText = "https://example.com/deck"
        await model.fetchDecklistFromURL()
        #expect((model.urlError) == nil)
        #expect(model.importText.contains("4 Dreepy TWM 128"))
    }

    @MainActor
    @Test
    func testFetchReportsNoDecklistHonestly() async throws {
        let model = try makeModel(fetcher: StubFetcher(result: .success("<html><body>JS app</body></html>")))
        model.urlText = "https://example.com/deck"
        await model.fetchDecklistFromURL()
        #expect((model.urlError) == (L10n.Decks.Import.urlNoDecklist))
        #expect(model.importText.isEmpty)
    }

    @MainActor
    @Test
    func testFetchReportsHTTPError() async throws {
        let model = try makeModel(fetcher: StubFetcher(result: .failure(.httpStatus(404))))
        model.urlText = "https://example.com/missing"
        await model.fetchDecklistFromURL()
        #expect((model.urlError) == (L10n.Decks.Import.urlHTTPError(404)))
    }

    @MainActor
    @Test
    func testFetchRejectsInvalidURLWithoutFetching() async throws {
        let model = try makeModel(fetcher: StubFetcher(result: .success("4 Dreepy TWM 128")))
        model.urlText = "not a url"
        await model.fetchDecklistFromURL()
        #expect((model.urlError) == (L10n.Decks.Import.urlInvalid))
    }
}
