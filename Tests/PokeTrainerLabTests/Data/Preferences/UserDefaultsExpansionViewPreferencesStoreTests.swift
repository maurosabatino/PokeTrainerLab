import XCTest
@testable import PokeTrainerLab

final class UserDefaultsExpansionViewPreferencesStoreTests: XCTestCase {
    private var suiteName: String!
    private var userDefaults: UserDefaults!

    override func setUp() {
        super.setUp()

        suiteName = "UserDefaultsExpansionViewPreferencesStoreTests-\(UUID().uuidString)"
        userDefaults = UserDefaults(suiteName: suiteName)
        userDefaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        userDefaults.removePersistentDomain(forName: suiteName)
        userDefaults = nil
        suiteName = nil

        super.tearDown()
    }

    func test_load_returnsDefaultWhenNoPreferencesWereSaved() {
        let sut = UserDefaultsExpansionViewPreferencesStore(
            userDefaults: userDefaults
        )

        let preferences = sut.load()

        XCTAssertEqual(preferences, .default)
    }

    func test_load_returnsSavedPreferences() {
        let sut = UserDefaultsExpansionViewPreferencesStore(
            userDefaults: userDefaults
        )

        let savedPreferences = ExpansionViewPreferences(
            displayMode: .master,
            sortMode: .name
        )

        sut.save(savedPreferences)

        let loadedPreferences = sut.load()

        XCTAssertEqual(loadedPreferences, savedPreferences)
    }

    func test_load_returnsDefaultWhenSavedDataIsInvalid() {
        userDefaults.set(
            Data("invalid".utf8),
            forKey: "pokeTrainerLab.expansionViewPreferences"
        )

        let sut = UserDefaultsExpansionViewPreferencesStore(
            userDefaults: userDefaults
        )

        let preferences = sut.load()

        XCTAssertEqual(preferences, .default)
    }
}
