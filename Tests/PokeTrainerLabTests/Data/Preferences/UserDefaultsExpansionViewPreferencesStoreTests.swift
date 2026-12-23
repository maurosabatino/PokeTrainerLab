import Foundation
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class ExpansionViewPrefsStoreTests {
    private var suiteName: String!
    private var userDefaults: UserDefaults!

    init() {
        suiteName = "ExpansionViewPrefsStoreTests-\(UUID().uuidString)"
        userDefaults = UserDefaults(suiteName: suiteName)
        userDefaults.removePersistentDomain(forName: suiteName)
    }

    deinit {
        userDefaults.removePersistentDomain(forName: suiteName)
        userDefaults = nil
        suiteName = nil

    }

    @Test
    func test_load_returnsDefaultWhenNoPreferencesWereSaved() {
        let sut = ExpansionViewPrefsStore(
            userDefaults: userDefaults
        )

        let preferences = sut.load()

        #expect(preferences == .default)
    }

    @Test
    func test_load_returnsSavedPreferences() {
        let sut = ExpansionViewPrefsStore(
            userDefaults: userDefaults
        )

        let savedPreferences = ExpansionViewPreferences(
            displayMode: .master,
            sortMode: .name,
            ownershipFilter: .missing
        )

        sut.save(savedPreferences)

        let loadedPreferences = sut.load()

        #expect(loadedPreferences == savedPreferences)
    }

    @Test
    func testLegacyPreferenceDefaultsOwnershipWithoutLosingLayoutAndSort() throws {
        struct Legacy: Encodable {
            let displayMode: String
            let sortMode: String
        }
        let legacy = Legacy(displayMode: "master", sortMode: "name")
        userDefaults.set(try JSONEncoder().encode(legacy), forKey: "pokeTrainerLab.expansionViewPreferences")
        let loaded = ExpansionViewPrefsStore(userDefaults: userDefaults).load()
        #expect(loaded.displayMode == .master)
        #expect(loaded.sortMode == .name)
        #expect(loaded.ownershipFilter == .all)
    }

    @Test
    func test_load_returnsDefaultWhenSavedDataIsInvalid() {
        userDefaults.set(
            Data("invalid".utf8),
            forKey: "pokeTrainerLab.expansionViewPreferences"
        )

        let sut = ExpansionViewPrefsStore(
            userDefaults: userDefaults
        )

        let preferences = sut.load()

        #expect(preferences == .default)
    }
}
