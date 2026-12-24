import PokeTrainerLabDomain
import Security
import Foundation
import Testing
import XCTest
@testable import PokeTrainerLab

@MainActor
@Suite(.serialized)
final class ShoppingListViewModelTests {
    @Test
    func test_loadAggregatesMissingCardsAcrossDecks() async {
        let card = Self.makeCard()
        let model = ShoppingListViewModel(
            cardRepository: ShoppingStubCardRepository(cards: [card]),
            cardOwnershipRepository: ShoppingStubOwnershipRepository(
                ownerships: [CardOwnership(variantID: card.id, copiesCount: 1)]
            ),
            deckRepository: ShoppingStubDeckRepository(decks: [
                Self.makeDeck(name: "A", card: card, quantity: 4),
                Self.makeDeck(name: "B", card: card, quantity: 3)
            ])
        )

        await model.load()

        #expect((model.errorMessage) == nil)
        #expect((model.deckCount) == 2)
        #expect((model.shoppingList.items.count) == 1)
        #expect((model.shoppingList.items.first?.missing) == 3)
        #expect((model.representativeCard(for: model.shoppingList.items[0])?.id) == (card.id))
        #expect((model.exportText()) == "3 Spinarak ME3 1")
    }

    @Test
    func test_loadFailureSurfacesErrorMessage() async {
        let model = ShoppingListViewModel(
            cardRepository: ShoppingStubCardRepository(cards: []),
            deckRepository: ShoppingFailingDeckRepository()
        )

        await model.load()

        #expect((model.errorMessage) != nil)
        #expect(model.shoppingList.isEmpty)
        #expect(!(model.isLoading))
    }

    @Test
    func test_purchasePlanUsesCachedPricingAndPersistedBudget() async throws {
        let card = Self.makeCard()
        let suiteName = "ShoppingListViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = ShoppingListViewModel(
            cardRepository: ShoppingStubCardRepository(cards: [card]),
            deckRepository: ShoppingStubDeckRepository(decks: [
                Self.makeDeck(name: "A", card: card, quantity: 2)
            ]),
            pricingProvider: ShoppingStubPricingProvider(),
            userDefaults: defaults
        )

        await model.load()
        model.setBudgetEUR(5)

        #expect((model.purchasePlan.lines.first?.unitPriceEUR) == 2)
        #expect((model.purchasePlan.estimatedTotalEUR) == 4)
        #expect((model.purchasePlan.lines.first?.fitsBudget) == true)
        #expect((model.purchasePlan.remainingBudgetEUR) == 1)

        let reloaded = ShoppingListViewModel(
            cardRepository: ShoppingStubCardRepository(cards: [card]),
            deckRepository: ShoppingStubDeckRepository(decks: []),
            userDefaults: defaults
        )
        #expect((reloaded.budgetEUR) == 5)
    }

    private static func makeCard() -> PokemonCard {
        PokemonCard(
            id: "me3-1",
            identity: CardIdentity(
                variantID: "me3-1",
                functionalCardID: "spinarak",
                deckLimitID: "spinarak",
                localizedNameKey: "spinarak"
            ),
            name: "Spinarak",
            cardType: .pokemon,
            language: .english,
            setCode: "me3",
            setAbbreviation: "MEE",
            collectorNumber: CollectorNumber(full: "001/088", numerator: "1", denominator: "88", numeric: 1),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil)
        )
    }

    private static func makeDeck(name: String, card: PokemonCard, quantity: Int) -> Deck {
        Deck(
            name: name,
            cards: [
                DeckCard(
                    variantID: card.id,
                    functionalCardID: card.identity.functionalCardID,
                    deckLimitID: card.identity.deckLimitID,
                    section: .pokemon,
                    quantity: quantity
                )
            ]
        )
    }
}

private struct ShoppingStubCardRepository: CardRepository {
    let cards: [PokemonCard]

    func cards() async throws -> [PokemonCard] { cards }
    func cards(set _: CardSet) async throws -> [PokemonCard] { cards }
    func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard { cards[0] }

    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        cards
    }

    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        cards
    }

    func cards(
        setAbbreviation _: String,
        collectorNumber _: String,
        language _: CardLanguage
    ) async throws -> [PokemonCard] {
        cards
    }
}

private struct ShoppingStubOwnershipRepository: CardOwnershipRepository {
    let ownerships: [CardOwnership]

    func ownerships() async throws -> [CardOwnership] { ownerships }
    func ownership(for _: String) async throws -> CardOwnership? { nil }
    func save(_: CardOwnership) async throws {}
    func deleteOwnership(for _: String) async throws {}
}

private struct ShoppingStubDeckRepository: DeckRepository {
    let decks: [Deck]

    func decks() async throws -> [Deck] { decks }
    func deck(id _: Deck.ID) async throws -> Deck? { nil }
    func save(_: Deck) async throws {}
    func delete(id _: Deck.ID) async throws {}
}

private struct ShoppingFailingDeckRepository: DeckRepository {
    struct Failure: Error {}

    func decks() async throws -> [Deck] { throw Failure() }
    func deck(id _: Deck.ID) async throws -> Deck? { nil }
    func save(_: Deck) async throws {}
    func delete(id _: Deck.ID) async throws {}
}

private struct ShoppingStubPricingProvider: CardPricingProvider {
    func cachedPricing(cardID: String, language: CardLanguage) async throws -> CardPricing? {
        CardPricing(
            variantID: cardID,
            language: language,
            sourceProvider: .tcgDex,
            entries: [CardPriceEntry(market: .cardmarket, currencyCode: "EUR", trend: 2)]
        )
    }

    func refreshPricing(cardID: String, language: CardLanguage) async throws -> CardPricing? {
        nil
    }
}

// The live Keychain requires a signed host; XCTest provides a dynamic skip.
@MainActor
final class CardTraderKeychainEntitlementTests: XCTestCase {
    func testCardTraderKeychainRoundTrip() throws {
        let keychain = KeychainAPIKeyStore(service: "com.maurosabatino.poketrainerlab.tests.\(UUID())")
        let store = KeychainCardTraderTokenStore(store: keychain)
        defer { try? store.removeToken() }
        let initialToken: String?
        do {
            initialToken = try store.loadToken()
        } catch let error as KeychainAPIKeyStoreError where error.status == errSecMissingEntitlement {
            throw XCTSkip("The test host needs code signing to access the Keychain")
        }
        XCTAssertNil(initialToken)
        try keychain.saveSecret("legacy-token", account: "cardtrader")
        XCTAssertEqual(try store.loadToken(), "legacy-token")
        try store.saveToken("fake-token")
        XCTAssertEqual(try store.loadToken(), "fake-token")
        try store.saveToken("replacement")
        XCTAssertEqual(try store.loadToken(), "replacement")
        try store.removeToken()
        XCTAssertNil(try store.loadToken())
    }

}
