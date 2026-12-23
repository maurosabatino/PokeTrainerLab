import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class MarketplacePrintingLinkTests {
    private let baseID = "30th-154_it-IT"

    private func card(id: String? = nil, number: String = "154") -> PokemonCard {
        TestCardFactory.make(.init(
            id: id ?? baseID, setCode: "30th", setAbbreviation: "30C",
            collectorNumberFull: "\(number)/128", collectorNumberNumerator: number, language: .appDefault
        ))
    }

    private func pricing(
        base: String? = nil, productIDs: [String: Int]? = nil, ids: [String] = ["908355"]
    ) -> CardPricing {
        CardPricing(
            variantID: base ?? baseID, language: .appDefault, sourceProvider: .tcgDex,
            entries: ids.map { .init(market: .cardmarket, currencyCode: "EUR", productID: $0) },
            cardmarketProductIDsByPrinting: productIDs
        )
    }

    @Test
    func testCardTraderUsesOnlyTheMappingForTheSelectedPrinting() throws {
        let mapping = CardTraderMapping(
            variantID: baseID, blueprintID: 406815, source: .userConfirmed, confirmedAt: .distantPast
        )
        let exact = try #require(MarketplacePrintingLink(
            marketplace: .cardTrader, card: card(), pricing: nil, cardTraderMapping: mapping
        ))
        #expect((exact.kind) == .exactProduct)
        #expect((exact.url.absoluteString) == "https://www.cardtrader.com/en-EU/cards/406815")

        let other = card(id: "30th-090_it-IT", number: "090")
        let fallback = try #require(MarketplacePrintingLink(
            marketplace: .cardTrader, card: other, pricing: nil, cardTraderMapping: mapping
        ))
        #expect((fallback.kind) == .search)
        #expect(fallback.url.path.hasSuffix("/blueprints_search"))
    }

    @Test
    func testCardmarketExactGengarUsesNumericProductRedirect() throws {
        let link = try #require(MarketplacePrintingLink(
            marketplace: .cardmarket, card: card(), pricing: pricing(), cardTraderMapping: nil
        ))
        #expect((link.kind) == .exactProduct)
        #expect((link.url.absoluteString) == "https://www.cardmarket.com/en/Pokemon/Products?idProduct=908355")
    }

    @Test
    func testCardmarketDetailedProductTakesPrecedenceAndNeverBorrowsBaseForSibling() throws {
        let sibling = baseID + "__holo+stamp-league"
        let current = pricing(productIDs: [baseID: 908355, sibling: 991234])
        let exact = try #require(MarketplacePrintingLink(
            marketplace: .cardmarket, card: card(id: sibling), pricing: current, cardTraderMapping: nil
        ))
        #expect((exact.kind) == .exactProduct)
        #expect(exact.url.absoluteString.hasSuffix("idProduct=991234"))

        for incomplete in [pricing(), pricing(productIDs: [:]), pricing(productIDs: [baseID: 908355])] {
            let fallback = try #require(MarketplacePrintingLink(
                marketplace: .cardmarket, card: card(id: sibling), pricing: incomplete, cardTraderMapping: nil
            ))
            #expect((fallback.kind) == .search)
            let query = URLComponents(url: fallback.url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
            #expect(query?.hasSuffix("30C154") == true)
        }
    }

    @Test
    func testCardmarketDoesNotCallAConflictingOrStalePriceAnExactMatch() throws {
        for unsafe in [
            pricing(base: "30th-090_it-IT"),
            pricing(productIDs: [:]),
            pricing(ids: ["908355", "907697"]),
            pricing(ids: ["0", "not-a-number"])
        ] {
            let link = try #require(MarketplacePrintingLink(
                marketplace: .cardmarket, card: card(), pricing: unsafe, cardTraderMapping: nil
            ))
            #expect((link.kind) == .search)
        }
    }

    @Test
    func testJapanesePrintingUsesExactProviderBlueprintWithoutTokenOrNameMatching() throws {
        let id = "M6-001_ja-JP"
        let pokemon = TestCardFactory.make(.init(id: id, name: "ヘラクロス", setCode: "M6",
                                                 collectorNumberNumerator: "001", language: .japanese))
        let prices = CardPricing(variantID: id, language: .japanese, sourceProvider: .tcgDex,
                                 entries: [], cardmarketProductIDsByPrinting: [id: 899786],
                                 cardTraderBlueprintIDsByPrinting: [id: 403029])
        let link = try #require(MarketplacePrintingLink(marketplace: .cardTrader, card: pokemon,
                                                        pricing: prices, cardTraderMapping: nil))
        #expect((link.url.path) == "/en-EU/cards/403029")
        #expect((link.kind) == .exactProduct)
        let sibling = TestCardFactory.make(.init(id: id + "__reverse", name: "ヘラクロス", setCode: "M6",
                                                 collectorNumberNumerator: "001", language: .japanese))
        let absent = try #require(MarketplacePrintingLink(marketplace: .cardTrader, card: sibling,
                                                          pricing: prices, cardTraderMapping: nil))
        #expect((absent.kind) == .search)
        let confirmed = CardTraderMapping(variantID: id, blueprintID: 999, source: .userConfirmed, confirmedAt: .distantPast)
        let override = try #require(MarketplacePrintingLink(marketplace: .cardTrader, card: pokemon,
                                                            pricing: prices, cardTraderMapping: confirmed))
        #expect((override.url.path) == "/en-EU/cards/999")
        let cm = try #require(MarketplacePrintingLink(marketplace: .cardmarket, card: pokemon,
                                                      pricing: prices, cardTraderMapping: nil, preferences: .default))
        let query = URLComponents(url: cm.url, resolvingAgainstBaseURL: false)?.queryItems
        #expect((query?.first { $0.name == "language" }?.value) == "7")
        #expect((query?.first { $0.name == "minCondition" }?.value) == "2")
    }

    @Test
    func testOnlyExactCardmarketLinkRequestsOfferFilters() throws {
        let preferences = MarketplacePreferences(minimumCondition: .mintOnly, languageCodes: ["it", "en"])
        let link = try #require(MarketplacePrintingLink(marketplace: .cardmarket, card: card(),
                                                        pricing: pricing(), cardTraderMapping: nil, preferences: preferences))
        let query = URLComponents(url: link.url, resolvingAgainstBaseURL: false)?.queryItems
        #expect((query?.first { $0.name == "language" }?.value) == "5,1")
        #expect((query?.first { $0.name == "minCondition" }?.value) == "1")
        let search = try #require(MarketplacePrintingLink(marketplace: .cardmarket, card: card(),
                                                          pricing: nil, cardTraderMapping: nil, preferences: preferences))
        #expect((search.kind) == .search)
        #expect((URLComponents(url: search.url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "language" }) == nil)
    }

}
