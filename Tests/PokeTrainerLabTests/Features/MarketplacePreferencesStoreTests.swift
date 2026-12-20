import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class MarketplacePreferencesStoreTests: XCTestCase {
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

    func testStorePersistsEveryChange() {
        let repository = FakeRepository()
        let store = MarketplacePreferencesStore(repository: repository)

        store.setEnabled(false, for: .cardmarket, in: .japanese)
        store.setLinkOpening(.inApp)
        store.setMinimumCondition(.mintOnly)
        store.setLanguage("ja", enabled: true)

        XCTAssertEqual(repository.saveCount, 4)
        XCTAssertEqual(repository.stored, store.preferences)
        XCTAssertFalse(
            store.preferences.selection(for: .japanese)
                .isCardmarketEnabled
        )
        XCTAssertTrue(
            store.preferences.selection(for: .international)
                .isCardmarketEnabled
        )
        XCTAssertEqual(store.preferences.linkOpening, .inApp)
        XCTAssertEqual(store.preferences.minimumCondition, .mintOnly)
        XCTAssertEqual(store.preferences.languageCodes, ["it", "ja"])
    }

    func testUserDefaultsRepositoryDefaultsAndRoundTrips() throws {
        let suite = "MarketplacePreferencesStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = UserDefaultsMarketplacePreferencesRepository(
            userDefaults: defaults
        )

        XCTAssertEqual(repository.load(), .default)

        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardTrader, in: .international)
        preferences.linkOpening = .inApp
        repository.save(preferences)
        XCTAssertEqual(repository.load(), preferences)
    }

    func testUserDefaultsRepositoryCorruptedValueReadsAsDefault() throws {
        let suite = "MarketplacePreferencesStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(
            Data("not json".utf8),
            forKey: "pokeTrainerLab.marketplace.preferences"
        )
        let repository = UserDefaultsMarketplacePreferencesRepository(
            userDefaults: defaults
        )
        XCTAssertEqual(repository.load(), .default)
    }
}
