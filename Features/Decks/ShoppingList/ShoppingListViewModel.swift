import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class ShoppingListViewModel {
    private(set) var shoppingList = ShoppingList(items: [])
    private(set) var representativeCardsByDeckLimitID: [String: PokemonCard] = [:]
    private(set) var deckCount = 0
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository
    private let buildShoppingListUseCase: BuildShoppingListUseCase
    private let exportShoppingListUseCase: ExportShoppingListUseCase
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository,
        buildShoppingListUseCase: BuildShoppingListUseCase = BuildShoppingListUseCase(),
        exportShoppingListUseCase: ExportShoppingListUseCase = ExportShoppingListUseCase(),
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.buildShoppingListUseCase = buildShoppingListUseCase
        self.exportShoppingListUseCase = exportShoppingListUseCase
        self.logger = logger
    }

    func load() async {
        isLoading = true
        errorMessage = nil

        do {
            async let decksTask = deckRepository.decks()
            async let catalogTask = cardRepository.cards()
            async let ownershipsTask = cardOwnershipRepository?.ownerships() ?? []

            let decks = try await decksTask
            let catalog = try await catalogTask
            let ownerships = try await ownershipsTask

            let cardsByVariantID = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
            deckCount = decks.count
            shoppingList = buildShoppingListUseCase.execute(
                decks: decks,
                ownerships: ownerships,
                cardsByVariantID: cardsByVariantID
            )
            representativeCardsByDeckLimitID = Self.representativeCards(
                decks: decks,
                cardsByVariantID: cardsByVariantID
            )
        } catch {
            logger?.error("Failed loading shopping list: \(error)")
            errorMessage = L10n.Decks.Shopping.loadError
        }

        isLoading = false
    }

    func exportText() -> String {
        exportShoppingListUseCase.execute(
            shoppingList: shoppingList,
            representativeCardsByDeckLimitID: representativeCardsByDeckLimitID
        )
    }

    func representativeCard(for item: ShoppingListItem) -> PokemonCard? {
        representativeCardsByDeckLimitID[item.deckLimitID]
    }

    /// Picks, per `deckLimitID`, a printing actually referenced by a deck so
    /// artwork and set info match what the player put in their lists.
    private static func representativeCards(
        decks: [Deck],
        cardsByVariantID: [String: PokemonCard]
    ) -> [String: PokemonCard] {
        var result: [String: PokemonCard] = [:]
        for deck in decks {
            for deckCard in deck.cards where result[deckCard.deckLimitID] == nil {
                if let card = cardsByVariantID[deckCard.variantID] {
                    result[deckCard.deckLimitID] = card
                }
            }
        }
        return result
    }
}
