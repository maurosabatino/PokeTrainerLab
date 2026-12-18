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
    /// Stored pricing snapshots by `deckLimitID`, read from the local
    /// cache only: opening this screen never triggers a price refresh.
    private(set) var pricingByDeckLimitID: [String: CardPricing] = [:]
    private(set) var budgetEUR: Double?
    /// CardTrader Zero completion cost, computed only on explicit
    /// user action (network + rate limit), never on screen load.
    private(set) var cardTraderCostOutcome: CardTraderDeckCostOutcome?
    private(set) var isCalculatingCardTraderCost = false
    private(set) var cardTraderCostErrorMessage: String?

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository
    private let buildShoppingListUseCase: BuildShoppingListUseCase
    private let exportShoppingListUseCase: ExportShoppingListUseCase
    private let pricingProvider: (any CardPricingProvider)?
    private var cardTraderReferences: [String: CardTraderCardReference] = [:]
    private let cardSetRepository: (any CardSetRepository)?
    private let cardTraderWorkspace: CardTraderWorkspace?
    private let userDefaults: UserDefaults
    private let logger: AppLogger?

    private static let budgetDefaultsKey = "decks.shopping.budgetEUR.v1"

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository,
        buildShoppingListUseCase: BuildShoppingListUseCase = BuildShoppingListUseCase(),
        exportShoppingListUseCase: ExportShoppingListUseCase = ExportShoppingListUseCase(),
        pricingProvider: (any CardPricingProvider)? = nil,
        cardTraderWorkspace: CardTraderWorkspace? = nil,
        cardSetRepository: (any CardSetRepository)? = nil,
        userDefaults: UserDefaults = .standard,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.buildShoppingListUseCase = buildShoppingListUseCase
        self.exportShoppingListUseCase = exportShoppingListUseCase
        self.pricingProvider = pricingProvider
        self.cardSetRepository = cardSetRepository
        self.cardTraderWorkspace = cardTraderWorkspace
        self.userDefaults = userDefaults
        self.logger = logger
        let storedBudget = userDefaults.object(forKey: Self.budgetDefaultsKey) as? Double
        budgetEUR = storedBudget.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }

    /// Missing cards priced from stored snapshots against the budget.
    var purchasePlan: PurchasePlan {
        BuildPurchasePlanUseCase().execute(.init(
            shoppingList: shoppingList,
            pricingByDeckLimitID: pricingByDeckLimitID,
            budgetEUR: budgetEUR
        ))
    }

    func setBudgetEUR(_ budget: Double?) {
        budgetEUR = budget.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        if let budgetEUR {
            userDefaults.set(budgetEUR, forKey: Self.budgetDefaultsKey)
        } else {
            userDefaults.removeObject(forKey: Self.budgetDefaultsKey)
        }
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

            let cardsByVariantID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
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
            pricingByDeckLimitID = await loadCachedPricing()
            if cardTraderWorkspace != nil {
                await buildCardTraderReferences(catalog: catalog)
            }
        } catch {
            logger?.error("Failed loading shopping list: \(error)")
            errorMessage = L10n.Decks.Shopping.loadError
        }

        isLoading = false
    }

    var hasCardTrader: Bool { cardTraderWorkspace != nil }

    /// Prices every missing card from Zero offers (cheapest-first,
    /// quantities respected). Disabled/no-token is an honest error
    /// message, not a silent zero total.
    func calculateCardTraderCost() async {
        guard let cardTraderWorkspace, !isCalculatingCardTraderCost else { return }
        let service = CardTraderQuoteService(workspace: cardTraderWorkspace)
        guard service.isEnabled else {
            cardTraderCostErrorMessage = L10n.CardTrader.quoteDisabledHint
            return
        }
        isCalculatingCardTraderCost = true
        cardTraderCostErrorMessage = nil
        defer { isCalculatingCardTraderCost = false }
        let lines = shoppingList.items.map { item in
            CardTraderDeckCostRequestLine(
                deckLimitID: item.deckLimitID, name: item.name,
                missingCopies: item.missing,
                reference: cardTraderReferences[item.deckLimitID]
            )
        }
        cardTraderCostOutcome = await service.deckCost(lines: lines)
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

    private func buildCardTraderReferences(catalog: [PokemonCard]) async {
        let englishBySet = Dictionary(grouping: catalog.filter { $0.language == .english }, by: \.setCode)
        var englishSets: [String: String] = [:]
        do {
            let sets = try await cardSetRepository?.sets(language: .english) ?? []
            englishSets = Dictionary(sets.map { ($0.code, $0.name) }, uniquingKeysWith: { first, _ in first })
        } catch {
            logger?.warning("English set names unavailable for CardTrader matching")
        }

        cardTraderReferences = representativeCardsByDeckLimitID.mapValues { card in
            let english = englishBySet[card.setCode]?.first {
                $0.collectorNumber.numerator == card.collectorNumber.numerator
            }
            return CardTraderCardReference(
                variantID: card.id, name: english?.name ?? card.name, setCode: card.setCode,
                setAbbreviation: card.setAbbreviation, setName: englishSets[card.setCode],
                collectorNumber: card.collectorNumber.numerator
            )
        }
    }

    /// Cached pricing for each missing card's representative printing.
    /// Failures leave the card unpriced instead of failing the screen.
    private func loadCachedPricing() async -> [String: CardPricing] {
        guard let pricingProvider else { return [:] }
        var result: [String: CardPricing] = [:]
        for item in shoppingList.items {
            guard let card = representativeCardsByDeckLimitID[item.deckLimitID],
                  card.sourceMetadata.provider == .tcgDex else { continue }
            let remoteID = "\(card.setCode)-\(card.collectorNumber.numerator)"
            do {
                if let pricing = try await pricingProvider.cachedPricing(
                    cardID: remoteID,
                    language: card.language
                ) {
                    result[item.deckLimitID] = pricing
                }
            } catch {
                logger?.warning("Cached pricing unavailable for \(item.deckLimitID): \(error)")
            }
        }
        return result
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
