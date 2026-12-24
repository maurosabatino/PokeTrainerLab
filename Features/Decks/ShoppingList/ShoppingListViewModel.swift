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
        userDefaults: UserDefaults = .standard,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.buildShoppingListUseCase = buildShoppingListUseCase
        self.exportShoppingListUseCase = exportShoppingListUseCase
        self.pricingProvider = pricingProvider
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

    @ObservationIgnored private var loadGeneration = UUID()

    func load(loans: [CardLoan] = []) async {
        let generation = UUID()
        loadGeneration = generation
        isLoading = true
        defer { if loadGeneration == generation { isLoading = false } }
        errorMessage = nil

        do {
            async let decksTask = deckRepository.decks()
            async let ownershipsTask = cardOwnershipRepository?.ownerships() ?? []

            let decks = try await decksTask
            let ownerships = try await ownershipsTask

            // Gap analysis only needs identity + name for the
            // printings decks reference or the user owns: targeted
            // summaries instead of the whole catalog with its JSON
            // blobs (performance audit 2026-12-19).
            let wantedVariantIDs = Array(Set(
                decks.flatMap { $0.cards.map(\.variantID) } + ownerships.map(\.variantID)
                    + loans.map(\.variantID)
            ))
            let summaries = try await cardRepository.cardSummaries(variantIDs: wantedVariantIDs)
            guard !Task.isCancelled, loadGeneration == generation else { return }
            let summariesByVariantID = Dictionary(
                summaries.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            deckCount = decks.count
            shoppingList = buildShoppingListUseCase.execute(
                decks: decks,
                ownerships: ownerships,
                summariesByVariantID: summariesByVariantID,
                loans: loans
            )
            let representatives = try await representativeCards(decks: decks, summariesByVariantID: summariesByVariantID)
            guard !Task.isCancelled, loadGeneration == generation else { return }
            representativeCardsByDeckLimitID = representatives
            pricingByDeckLimitID = [:]
            isLoading = false
            let pricing = await loadCachedPricing(items: shoppingList.items, representatives: representatives)
            guard !Task.isCancelled, loadGeneration == generation else { return }
            pricingByDeckLimitID = pricing
        } catch {
            guard !Task.isCancelled, loadGeneration == generation else { return }
            logger?.error("Failed loading shopping list: \(error)")
            errorMessage = L10n.Decks.Shopping.loadError
        }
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
                reference: representativeCardsByDeckLimitID[item.deckLimitID]
                    .map { CardTraderCardReference(card: $0) }
            )
        }
        let outcome = await service.deckCost(lines: lines)
        guard !Task.isCancelled else { return }
        cardTraderCostOutcome = outcome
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

    /// Cached pricing for each missing card's representative printing.
    /// Failures leave the card unpriced instead of failing the screen.
    private func loadCachedPricing(
        items: [ShoppingListItem], representatives: [String: PokemonCard]
    ) async -> [String: CardPricing] {
        guard let pricingProvider else { return [:] }
        var result: [String: CardPricing] = [:]
        for item in items {
            guard !Task.isCancelled else { break }
            guard let card = representatives[item.deckLimitID],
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
    /// Selection runs on summaries; only the chosen representatives
    /// (at most one per deck card) are loaded as full cards, which
    /// the view, pricing and CardTrader reference still consume.
    private func representativeCards(
        decks: [Deck],
        summariesByVariantID: [String: CardSummary]
    ) async throws -> [String: PokemonCard] {
        var chosen: [String: CardSummary] = [:]
        for deck in decks {
            for deckCard in deck.cards where chosen[deckCard.deckLimitID] == nil {
                if let summary = summariesByVariantID[deckCard.variantID] {
                    chosen[deckCard.deckLimitID] = summary
                }
            }
        }
        var result: [String: PokemonCard] = [:]
        for (deckLimitID, summary) in chosen {
            result[deckLimitID] = try await cardRepository.card(
                id: summary.id, language: summary.language
            )
        }
        return result
    }
}
