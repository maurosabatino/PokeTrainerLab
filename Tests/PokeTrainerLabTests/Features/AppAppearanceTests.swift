import Foundation
import Testing
import PokeTrainerLabDesignSystem
@testable import PokeTrainerLab

@MainActor
@Suite(.serialized)
final class AppAppearanceTests {
    @Test
    func test_freshPreferencesDefaultToStudio() throws {
        let name = "AppAppearanceTests-\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        #expect((AppAppearance(preferences: preferences).theme) == .studio)
    }

    @Test
    func test_styleChangesSurviveNewStoreInstances() throws {
        let name = "AppAppearanceTests-\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        let appearance = AppAppearance(preferences: preferences)
        appearance.theme = .album
        #expect((AppAppearance(preferences: preferences).theme) == .album)
        appearance.theme = .arena
        #expect((AppAppearance(preferences: preferences).theme) == .arena)
    }

    @Test
    func test_everyCatalogThemePersistsAcrossInstances() throws {
        let name = "AppAppearanceTests-\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        let appearance = AppAppearance(preferences: preferences)
        for theme in AppTheme.allCases {
            appearance.theme = theme
            #expect((AppAppearance(preferences: preferences).theme) == theme)
            #expect((AppAppearance.persistedTheme(preferences: preferences)) == theme)
        }
    }

    @Test
    func test_persistedRawValuesAreStable() {
        // Raw values are the on-disk selection key: renaming one would
        // silently reset existing users to Studio.
        #expect((AppTheme.studio.rawValue) == "studio")
        #expect((AppTheme.album.rawValue) == "album")
        #expect((AppTheme.arena.rawValue) == "arena")
        #expect((AppTheme.vetroProfondo.rawValue) == "vetro-profondo")
        #expect((AppTheme.notteHolo.rawValue) == "notte-holo")
    }

    @Test
    func test_unknownSavedStyleFallsBackWithoutChangingOtherPreferences() throws {
        let name = "AppAppearanceTests-\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        preferences.set("future-style", forKey: AppAppearance.storageKey)
        preferences.set("it-IT", forKey: "cardLanguage")
        #expect((AppAppearance(preferences: preferences).theme) == .studio)
        #expect((preferences.string(forKey: "cardLanguage")) == "it-IT")
    }

    @Test
    func test_injectedStoresAreIndependent() throws {
        let firstName = "AppAppearanceTests-\(UUID().uuidString)"
        let secondName = "AppAppearanceTests-\(UUID().uuidString)"
        let first = try #require(UserDefaults(suiteName: firstName))
        let second = try #require(UserDefaults(suiteName: secondName))
        defer {
            first.removePersistentDomain(forName: firstName)
            second.removePersistentDomain(forName: secondName)
        }
        AppAppearance(preferences: first).theme = .arena
        #expect((AppAppearance(preferences: second).theme) == .studio)
    }
}
