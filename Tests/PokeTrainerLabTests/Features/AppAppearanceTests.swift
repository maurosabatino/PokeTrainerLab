import XCTest
import PokeTrainerLabDesignSystem
@testable import PokeTrainerLab

@MainActor
final class AppAppearanceTests: XCTestCase {
    func test_freshPreferencesDefaultToStudio() throws {
        let name = "AppAppearanceTests-\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        XCTAssertEqual(AppAppearance(preferences: preferences).theme, .studio)
    }

    func test_styleChangesSurviveNewStoreInstances() throws {
        let name = "AppAppearanceTests-\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        let appearance = AppAppearance(preferences: preferences)
        appearance.theme = .album
        XCTAssertEqual(AppAppearance(preferences: preferences).theme, .album)
        appearance.theme = .arena
        XCTAssertEqual(AppAppearance(preferences: preferences).theme, .arena)
    }

    func test_everyCatalogThemePersistsAcrossInstances() throws {
        let name = "AppAppearanceTests-\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        let appearance = AppAppearance(preferences: preferences)
        for theme in AppTheme.allCases {
            appearance.theme = theme
            XCTAssertEqual(AppAppearance(preferences: preferences).theme, theme)
            XCTAssertEqual(AppAppearance.persistedTheme(preferences: preferences), theme)
        }
    }

    func test_persistedRawValuesAreStable() {
        // Raw values are the on-disk selection key: renaming one would
        // silently reset existing users to Studio.
        XCTAssertEqual(AppTheme.studio.rawValue, "studio")
        XCTAssertEqual(AppTheme.album.rawValue, "album")
        XCTAssertEqual(AppTheme.arena.rawValue, "arena")
        XCTAssertEqual(AppTheme.vetroProfondo.rawValue, "vetro-profondo")
        XCTAssertEqual(AppTheme.notteHolo.rawValue, "notte-holo")
    }

    func test_unknownSavedStyleFallsBackWithoutChangingOtherPreferences() throws {
        let name = "AppAppearanceTests-\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        preferences.set("future-style", forKey: AppAppearance.storageKey)
        preferences.set("it-IT", forKey: "cardLanguage")
        XCTAssertEqual(AppAppearance(preferences: preferences).theme, .studio)
        XCTAssertEqual(preferences.string(forKey: "cardLanguage"), "it-IT")
    }

    func test_injectedStoresAreIndependent() throws {
        let firstName = "AppAppearanceTests-\(UUID().uuidString)"
        let secondName = "AppAppearanceTests-\(UUID().uuidString)"
        let first = try XCTUnwrap(UserDefaults(suiteName: firstName))
        let second = try XCTUnwrap(UserDefaults(suiteName: secondName))
        defer {
            first.removePersistentDomain(forName: firstName)
            second.removePersistentDomain(forName: secondName)
        }
        AppAppearance(preferences: first).theme = .arena
        XCTAssertEqual(AppAppearance(preferences: second).theme, .studio)
    }
}
