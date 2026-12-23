import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

@MainActor
@Suite(.serialized)
final class MarketplacePreferencesStoreTests {
    private final class FakeRepository:
        MarketplacePreferencesRepository, @unchecked Sendable {
        var stored: MarketplacePreferences
        private(set) var saveCount = 0

        init(stored: MarketplacePreferences = .default) {
            self.stored = stored
        }

        func load() -> MarketplacePreferences { stored }

        func save(_ preferences: MarketplacePreferences) {
            stored = preferences
            saveCount += 1
        }
    }

    @Test
    func testStorePersistsEveryChange() {
        let repository = FakeRepository()
        let store = MarketplacePreferencesStore(repository: repository)

        store.setEnabled(false, for: .cardmarket, in: .japanese)
        store.setLinkOpening(.inApp)
        store.setMinimumCondition(.mintOnly)
        store.setLanguage("ja", enabled: true)

        #expect((repository.saveCount) == 4)
        #expect((repository.stored) == (store.preferences))
        #expect(!(store.preferences.selection(for: MarketplaceCatalog.japanese)
                .isCardmarketEnabled))
        #expect(store.preferences.selection(for: .international)
            .isCardmarketEnabled)
        #expect((store.preferences.linkOpening) == .inApp)
        #expect((store.preferences.minimumCondition) == .mintOnly)
        #expect((store.preferences.languageCodes) == ["it", "ja"])
    }

    @Test
    func testUserDefaultsRepositoryDefaultsAndRoundTrips() throws {
        let suite = "MarketplacePreferencesStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = UserDefaultsMarketplacePreferencesRepository(
            userDefaults: defaults
        )

        #expect((repository.load()) == .default)

        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardTrader, in: .international)
        preferences.linkOpening = .inApp
        repository.save(preferences)
        #expect((repository.load()) == preferences)
    }

    @Test
    func testUserDefaultsRepositoryCorruptedValueReadsAsDefault() throws {
        let suite = "MarketplacePreferencesStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(
            Data("not json".utf8),
            forKey: "pokeTrainerLab.marketplace.preferences"
        )
        let repository = UserDefaultsMarketplacePreferencesRepository(
            userDefaults: defaults
        )
        #expect((repository.load()) == .default)
    }
}
