import XCTest
@testable import PokeTrainerLabDomain

final class MarketplacePreferencesTests: XCTestCase {
    func testDefaultsBothEnabledBothCatalogsCardTraderPrimary() {
        let preferences = MarketplacePreferences.default
        for catalog in MarketplaceCatalog.allCases {
            let selection = preferences.selection(for: catalog)
            XCTAssertTrue(selection.isCardTraderEnabled)
            XCTAssertTrue(selection.isCardmarketEnabled)
            XCTAssertEqual(
                selection.enabledMarketplaces, [.cardTrader, .cardmarket]
            )
        }
        XCTAssertEqual(
            MarketplacePreferences.primaryMarketplace, .cardTrader
        )
        XCTAssertEqual(preferences.linkOpening, .browser)
        XCTAssertEqual(preferences.minimumCondition, .nearMintOrBetter)
        XCTAssertEqual(preferences.languageCodes, ["it"])
    }

    func testSelectionIsPerCatalog() {
        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardmarket, in: .japanese)
        preferences.setEnabled(false, for: .cardTrader, in: .international)

        XCTAssertTrue(
            preferences.selection(for: .international).isCardmarketEnabled
        )
        XCTAssertFalse(
            preferences.selection(for: .international).isCardTraderEnabled
        )
        XCTAssertTrue(
            preferences.selection(for: MarketplaceCatalog.japanese).isCardTraderEnabled
        )
        XCTAssertFalse(
            preferences.selection(for: MarketplaceCatalog.japanese).isCardmarketEnabled
        )
        XCTAssertEqual(
            preferences.selection(for: MarketplaceCatalog.japanese).enabledMarketplaces,
            [.cardTrader]
        )
    }

    func testCatalogFromCardLanguage() {
        XCTAssertEqual(
            MarketplaceCatalog(cardLanguage: .japanese), .japanese
        )
        XCTAssertEqual(
            MarketplaceCatalog(cardLanguage: .appDefault), .international
        )
        XCTAssertEqual(
            MarketplaceCatalog(cardLanguage: .english), .international
        )
    }

    func testLanguageSelectionNormalizesOrderAndDropsUnknown() {
        var preferences = MarketplacePreferences(
            languageCodes: ["ja", "xx", "it", "ja"]
        )
        XCTAssertEqual(preferences.languageCodes, ["it", "ja"])
        XCTAssertEqual(preferences.primaryLanguageCode, "it")

        preferences.setLanguage("it", enabled: false)
        XCTAssertEqual(preferences.languageCodes, ["ja"])
        preferences.setLanguage("en", enabled: true)
        XCTAssertEqual(preferences.languageCodes, ["en", "ja"])
        preferences.setLanguage("en", enabled: false)
        preferences.setLanguage("ja", enabled: false)
        XCTAssertTrue(preferences.languageCodes.isEmpty)
        XCTAssertNil(preferences.primaryLanguageCode)
    }

    func testDecodingMissingKeysUsesDefaults() throws {
        let decoded = try JSONDecoder().decode(
            MarketplacePreferences.self, from: Data("{}".utf8)
        )
        XCTAssertEqual(decoded, .default)
    }

    func testDecodingLegacyFlatSelectionAppliesToInternational() throws {
        let json = """
        {"isCardTraderEnabled":false,"isCardmarketEnabled":true}
        """
        let decoded = try JSONDecoder().decode(
            MarketplacePreferences.self, from: Data(json.utf8)
        )
        XCTAssertFalse(
            decoded.selection(for: .international).isCardTraderEnabled
        )
        XCTAssertTrue(
            decoded.selection(for: .international).isCardmarketEnabled
        )
        // Japanese catalog was not in the legacy value: defaults on.
        XCTAssertTrue(decoded.selection(for: MarketplaceCatalog.japanese).hasAnyEnabled)
        XCTAssertEqual(decoded.linkOpening, .browser)
    }

    func testRoundTripPreservesPerCatalogChoices() throws {
        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardTrader, in: .japanese)
        preferences.linkOpening = .inApp
        preferences.minimumCondition = .mintOnly
        preferences.languageCodes = ["en", "ja"]

        let data = try JSONEncoder().encode(preferences)
        let decoded = try JSONDecoder().decode(
            MarketplacePreferences.self, from: data
        )
        XCTAssertEqual(decoded, preferences)
    }

    /// Search pages expose no verified condition/language URL
    /// parameters: the filtered builder must not invent any.
    func testFilteredSearchURLAppendsNoInventedParameters() {
        var preferences = MarketplacePreferences.default
        preferences.minimumCondition = .mintOnly
        preferences.languageCodes = ["ja"]
        for marketplace in MarketplaceSearch.allCases {
            XCTAssertEqual(
                marketplace.searchURL(
                    cardName: "Pikachu ex", preferences: preferences
                ),
                marketplace.searchURL(cardName: "Pikachu ex")
            )
        }
    }

    func testMinimumConditionMapsToCardTraderCondition() {
        XCTAssertEqual(
            MarketplaceMinimumCondition.any.cardTraderCondition, .any
        )
        XCTAssertEqual(
            MarketplaceMinimumCondition.nearMintOrBetter
                .cardTraderCondition,
            .nearMintOrBetter
        )
        XCTAssertEqual(
            MarketplaceMinimumCondition.mintOnly.cardTraderCondition,
            .mintOnly
        )
    }
}
