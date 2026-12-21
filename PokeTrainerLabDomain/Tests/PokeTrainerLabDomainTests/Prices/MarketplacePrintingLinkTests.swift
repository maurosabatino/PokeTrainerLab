import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class MarketplacePrintingLinkTests: XCTestCase {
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

    func testCardTraderUsesOnlyTheMappingForTheSelectedPrinting() throws {
        let mapping = CardTraderMapping(
            variantID: baseID, blueprintID: 406815, source: .userConfirmed, confirmedAt: .distantPast
        )
        let exact = try XCTUnwrap(MarketplacePrintingLink(
            marketplace: .cardTrader, card: card(), pricing: nil, cardTraderMapping: mapping
        ))
        XCTAssertEqual(exact.kind, .exactProduct)
        XCTAssertEqual(exact.url.absoluteString, "https://www.cardtrader.com/en-EU/cards/406815")

        let other = card(id: "30th-090_it-IT", number: "090")
        let fallback = try XCTUnwrap(MarketplacePrintingLink(
            marketplace: .cardTrader, card: other, pricing: nil, cardTraderMapping: mapping
        ))
        XCTAssertEqual(fallback.kind, .search)
        XCTAssertTrue(fallback.url.path.hasSuffix("/blueprints_search"))
    }

    func testCardmarketExactGengarUsesNumericProductRedirect() throws {
        let link = try XCTUnwrap(MarketplacePrintingLink(
            marketplace: .cardmarket, card: card(), pricing: pricing(), cardTraderMapping: nil
        ))
        XCTAssertEqual(link.kind, .exactProduct)
        XCTAssertEqual(link.url.absoluteString, "https://www.cardmarket.com/en/Pokemon/Products?idProduct=908355")
    }

    func testCardmarketDetailedProductTakesPrecedenceAndNeverBorrowsBaseForSibling() throws {
        let sibling = baseID + "__holo+stamp-league"
        let current = pricing(productIDs: [baseID: 908355, sibling: 991234])
        let exact = try XCTUnwrap(MarketplacePrintingLink(
            marketplace: .cardmarket, card: card(id: sibling), pricing: current, cardTraderMapping: nil
        ))
        XCTAssertEqual(exact.kind, .exactProduct)
        XCTAssertTrue(exact.url.absoluteString.hasSuffix("idProduct=991234"))

        for incomplete in [pricing(), pricing(productIDs: [:]), pricing(productIDs: [baseID: 908355])] {
            let fallback = try XCTUnwrap(MarketplacePrintingLink(
                marketplace: .cardmarket, card: card(id: sibling), pricing: incomplete, cardTraderMapping: nil
            ))
            XCTAssertEqual(fallback.kind, .search)
            let query = URLComponents(url: fallback.url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
            XCTAssertTrue(query?.hasSuffix("30C154") == true)
        }
    }

    func testCardmarketDoesNotCallAConflictingOrStalePriceAnExactMatch() throws {
        for unsafe in [
            pricing(base: "30th-090_it-IT"),
            pricing(productIDs: [:]),
            pricing(ids: ["908355", "907697"]),
            pricing(ids: ["0", "not-a-number"])
        ] {
            let link = try XCTUnwrap(MarketplacePrintingLink(
                marketplace: .cardmarket, card: card(), pricing: unsafe, cardTraderMapping: nil
            ))
            XCTAssertEqual(link.kind, .search)
        }
    }
}
