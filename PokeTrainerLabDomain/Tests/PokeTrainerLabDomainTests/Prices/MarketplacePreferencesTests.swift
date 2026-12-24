import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class MarketplacePreferencesTests {
    @Test
    func testDefaultsBothEnabledBothCatalogsCardTraderPrimary() {
        let preferences = MarketplacePreferences.default
        for catalog in MarketplaceCatalog.allCases {
            let selection = preferences.selection(for: catalog)
            #expect(selection.isCardTraderEnabled)
            #expect(selection.isCardmarketEnabled)
            #expect((selection.enabledMarketplaces) == [.cardTrader, .cardmarket])
        }
        #expect((MarketplacePreferences.primaryMarketplace) == .cardTrader)
        #expect((preferences.linkOpening) == .browser)
        #expect((preferences.minimumCondition) == .nearMintOrBetter)
        #expect((preferences.languageCodes) == ["it"])
    }

    @Test
    func testSelectionIsPerCatalog() {
        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardmarket, in: .japanese)
        preferences.setEnabled(false, for: .cardTrader, in: .international)

        #expect(preferences.selection(for: .international).isCardmarketEnabled)
        #expect(!(preferences.selection(for: .international).isCardTraderEnabled))
        #expect(preferences.selection(for: MarketplaceCatalog.japanese).isCardTraderEnabled)
        #expect(!(preferences.selection(for: MarketplaceCatalog.japanese).isCardmarketEnabled))
        #expect((preferences.selection(for: MarketplaceCatalog.japanese).enabledMarketplaces) == [.cardTrader])
    }

    @Test
    func testCatalogFromCardLanguage() {
        #expect(MarketplaceCatalog(cardLanguage: .japanese) == .japanese)
        #expect(MarketplaceCatalog(cardLanguage: .appDefault) == .international)
        #expect(MarketplaceCatalog(cardLanguage: .english) == .international)
    }

    @Test
    func testLanguageSelectionNormalizesOrderAndDropsUnknown() {
        var preferences = MarketplacePreferences(
            languageCodes: ["ja", "xx", "it", "ja"]
        )
        #expect((preferences.languageCodes) == ["it", "ja"])
        #expect((preferences.primaryLanguageCode) == "it")

        preferences.setLanguage("it", enabled: false)
        #expect((preferences.languageCodes) == ["ja"])
        preferences.setLanguage("en", enabled: true)
        #expect((preferences.languageCodes) == ["en", "ja"])
        preferences.setLanguage("en", enabled: false)
        preferences.setLanguage("ja", enabled: false)
        #expect(preferences.languageCodes.isEmpty)
        #expect((preferences.primaryLanguageCode) == nil)
    }

    @Test
    func testDecodingMissingKeysUsesDefaults() throws {
        let decoded = try JSONDecoder().decode(
            MarketplacePreferences.self, from: Data("{}".utf8)
        )
        #expect(decoded == .default)
    }

    @Test
    func testDecodingLegacyFlatSelectionAppliesToInternational() throws {
        let json = """
        {"isCardTraderEnabled":false,"isCardmarketEnabled":true}
        """
        let decoded = try JSONDecoder().decode(
            MarketplacePreferences.self, from: Data(json.utf8)
        )
        #expect(!(decoded.selection(for: .international).isCardTraderEnabled))
        #expect(decoded.selection(for: .international).isCardmarketEnabled)
        // Japanese catalog was not in the legacy value: defaults on.
        #expect(decoded.selection(for: MarketplaceCatalog.japanese).hasAnyEnabled)
        #expect((decoded.linkOpening) == .browser)
    }

    @Test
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
        #expect(decoded == preferences)
    }

    /// Search pages expose no verified condition/language URL
    /// parameters: the filtered builder must not invent any.
    @Test
    func testFilteredSearchURLAppendsNoInventedParameters() {
        var preferences = MarketplacePreferences.default
        preferences.minimumCondition = .mintOnly
        preferences.languageCodes = ["ja"]
        for marketplace in MarketplaceSearch.allCases {
            #expect((marketplace.searchURL(
                cardName: "Pikachu ex", preferences: preferences
            )) == (marketplace.searchURL(cardName: "Pikachu ex")))
        }
    }

    @Test
    func testMinimumConditionMapsToCardTraderCondition() {
        #expect((MarketplaceMinimumCondition.any.cardTraderCondition) == (.any))
        #expect((MarketplaceMinimumCondition.nearMintOrBetter
                .cardTraderCondition) == .nearMintOrBetter)
        #expect((MarketplaceMinimumCondition.mintOnly.cardTraderCondition) == .mintOnly)
    }
}
