import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class CardDetailViewModel {
    private(set) var pricing: CardPricing?
    private(set) var isLoadingPricing = false
    private(set) var pricingErrorMessage: String?
    /// CardTrader Zero lookup for this card (BYOK, opt-in). Nil until
    /// the first lookup runs; `.disabled`/`.noToken` render as hints
    /// and never touch the network.
    private(set) var cardTraderOutcome: CardTraderQuoteOutcome?
    private(set) var isLoadingCardTrader = false
    private(set) var cardTraderErrorMessage: String?
    private(set) var card: PokemonCard?
    private(set) var variants: [PokemonCard] = []
    private(set) var ownershipsByVariantID: [String: CardOwnership] = [:]
    private(set) var deckUsages: [CardDeckUsage] = []
    private(set) var isLoading = false
    private(set) var isUpdatingOwnership = false
    private(set) var errorMessage: String?

    private let cardID: PokemonCard.ID
    private let cardLanguage: CardLanguage
    private let knownVariants: [PokemonCard]
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let findDecksUsingCardUseCase: FindDecksUsingCardUseCase
    private let buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase
    private let updateCardOwnershipUseCase: UpdateCardOwnershipUseCase
    private let logger: AppLogger?
    private var deepRepository: (any DeepCollectionRepository)?
    private let deepUseCase = DeepCollectionUseCase()

    func configure(deepRepository: (any DeepCollectionRepository)?) {
        if self.deepRepository == nil {
            self.deepRepository = deepRepository
        }
    }

    init(
        cardID: PokemonCard.ID,
        cardLanguage: CardLanguage,
        variants: [PokemonCard] = [],
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        findDecksUsingCardUseCase: FindDecksUsingCardUseCase = FindDecksUsingCardUseCase(),
        buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase = BuildExpansionOwnershipSummaryUseCase(),
        updateCardOwnershipUseCase: UpdateCardOwnershipUseCase = UpdateCardOwnershipUseCase(),
        logger: AppLogger? = nil
    ) {
        self.cardID = cardID
        self.cardLanguage = cardLanguage
        knownVariants = variants
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.findDecksUsingCardUseCase = findDecksUsingCardUseCase
        self.buildExpansionOwnershipSummaryUseCase = buildExpansionOwnershipSummaryUseCase
        self.updateCardOwnershipUseCase = updateCardOwnershipUseCase
        self.logger = logger
    }

    func load() async {
        isLoading = true
        errorMessage = nil

        do {
            let loadedCard = try await cardRepository.card(id: cardID, language: cardLanguage)

            card = loadedCard
            variants = sortedVariants(
                knownVariants.isEmpty ? [loadedCard] : knownVariants
            )

            await loadDeckUsages(for: loadedCard)

            if let cardOwnershipRepository {
                let ownerships = try await cardOwnershipRepository.ownerships()

                ownershipsByVariantID = Dictionary(
                    uniqueKeysWithValues: ownerships.map { ownership in
                        (
                            ownership.variantID,
                            ownership
                        )
                    }
                )
            }
        } catch {
            logger?.error("Failed loading card detail \(cardID): \(error)")
            card = nil
            variants = []
            ownershipsByVariantID = [:]
            deckUsages = []
            errorMessage = L10n.CardDetail.loadError
        }

        isLoading = false
    }

    /// Deck usage is shown only when a deck repository was injected.
    var showsDeckUsage: Bool { deckRepository != nil }

    private func loadDeckUsages(for card: PokemonCard) async {
        guard let deckRepository else {
            deckUsages = []
            return
        }
        do {
            let decks = try await deckRepository.decks()
            deckUsages = findDecksUsingCardUseCase.execute(card: card, decks: decks)
        } catch {
            // Deck usage is supplementary: log and keep the detail usable.
            logger?.error("Failed loading decks for card \(card.id): \(error)")
            deckUsages = []
        }
    }

    func loadPricing(using provider: (any CardPricingProvider)?) async {
        guard let card, let provider, card.sourceMetadata.provider == .tcgDex, !isLoadingPricing else { return }
        // The identity suffix also includes foil variants; the API ID uses set and collector number.
        let remoteID = "\(card.setCode)-\(card.collectorNumber.numerator)"
        isLoadingPricing = true
        pricingErrorMessage = nil
        defer { isLoadingPricing = false }
        do {
            pricing = try await provider.cachedPricing(cardID: remoteID, language: card.language)
        } catch {
            logger?.error("Failed loading cached prices: \(error)")
        }
        do {
            let refreshed = try await provider.refreshPricing(cardID: remoteID, language: card.language)
            try Task.checkCancellation()
            pricing = refreshed
            await capturePriceSnapshots(from: refreshed)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            logger?.error("Failed refreshing prices: \(error)")
            pricingErrorMessage = L10n.CardDetail.pricingError
        }
    }

    func loadCardTraderQuote(
        workspace: CardTraderWorkspace?, forceRefresh: Bool = false
    ) async {
        guard let card, let workspace, !isLoadingCardTrader else { return }
        isLoadingCardTrader = true
        cardTraderErrorMessage = nil
        defer { isLoadingCardTrader = false }
        do {
            cardTraderOutcome = try await CardTraderQuoteService(
                workspace: workspace
            ).outcome(
                for: CardTraderCardReference(card: card),
                forceRefresh: forceRefresh
            )
            if case let .quote(quote) = cardTraderOutcome,
               let snapshot = deepUseCase.snapshot(
                   from: quote, variantID: card.identity.variantID
               ) {
                await appendSnapshots([snapshot])
            }
        } catch let error as CardTraderError {
            cardTraderErrorMessage = L10n.CardTrader.errorText(error)
        } catch {
            logger?.error("CardTrader quote failed: \(type(of: error))")
            cardTraderErrorMessage = L10n.CardTrader.errorNetwork
        }
    }

    func confirmCardTraderMapping(
        candidate: CardTraderMappingCandidate,
        reference: CardTraderCardReference,
        workspace: CardTraderWorkspace?
    ) async {
        guard let workspace else { return }
        CardTraderQuoteService(workspace: workspace).confirmMapping(
            candidate: candidate, reference: reference
        )
        cardTraderOutcome = nil
        await loadCardTraderQuote(workspace: workspace)
    }

    func incrementOwnership(for variant: PokemonCard) async {
        await updateOwnership(
            for: variant,
            operation: .increment
        )
    }

    func decrementOwnership(for variant: PokemonCard) async {
        await updateOwnership(
            for: variant,
            operation: .decrement
        )
    }

    func copiesCount(for variant: PokemonCard) -> Int {
        ownershipsByVariantID[variant.identity.variantID]?.copiesCount ?? 0
    }

    func ownership(for variant: PokemonCard) -> CardOwnership? {
        ownershipsByVariantID[variant.identity.variantID]
    }

    func variantTitle(for variant: PokemonCard) -> String {
        guard variants.count > 1 else {
            return variant.foil?.type ?? "Regular"
        }

        if variant.foil?.isReverse == true {
            return "Reverse"
        }

        return variant.foil?.type ?? "Regular"
    }

    private func updateOwnership(
        for variant: PokemonCard,
        operation: OwnershipUpdateOperation
    ) async {
        guard let cardOwnershipRepository else {
            return
        }

        isUpdatingOwnership = true
        errorMessage = nil

        do {
            let updatedOwnership: CardOwnership = switch operation {
            case .increment:
                try await updateCardOwnershipUseCase.increment(
                    variantID: variant.identity.variantID,
                    repository: cardOwnershipRepository
                )

            case .decrement:
                try await updateCardOwnershipUseCase.decrement(
                    variantID: variant.identity.variantID,
                    repository: cardOwnershipRepository
                )
            }

            if updatedOwnership.isOwned {
                ownershipsByVariantID[updatedOwnership.variantID] = updatedOwnership
            } else {
                ownershipsByVariantID.removeValue(
                    forKey: updatedOwnership.variantID
                )
            }
            await trimPlacements(
                variantID: updatedOwnership.variantID,
                ownedCopies: updatedOwnership.copiesCount
            )
        } catch {
            logger?.error("Failed updating ownership for variant \(variant.identity.variantID): \(error)")
            errorMessage = L10n.CardDetail.ownershipError
        }

        isUpdatingOwnership = false
    }

    /// Dated price-history capture from the sources already in use:
    /// stored TCGdex pricing here, CardTrader Zero in the quote path.
    private func capturePriceSnapshots(from pricing: CardPricing?) async {
        guard let pricing else { return }
        await appendSnapshots(deepUseCase.snapshots(from: pricing))
    }

    private func appendSnapshots(_ snapshots: [PriceSnapshot]) async {
        guard let deepRepository, !snapshots.isEmpty else { return }
        do {
            try await deepRepository.appendPriceSnapshots(snapshots)
        } catch {
            logger?.warning("Price snapshot capture failed: \(error)")
        }
    }

    private func trimPlacements(variantID: String, ownedCopies: Int) async {
        guard let deepRepository else { return }
        do {
            let placements = try await deepRepository.placements()
                .filter { $0.variantID == variantID }
            let trimmed = deepUseCase.trimmedToOwned(
                placements: placements, variantID: variantID,
                ownedCopies: ownedCopies
            )
            if trimmed != placements {
                try await deepRepository.savePlacements(trimmed, for: variantID)
            }
        } catch {
            logger?.warning("Placement trim failed: \(error)")
        }
    }

    private func sortedVariants(_ variants: [PokemonCard]) -> [PokemonCard] {
        variants.sorted { lhs, rhs in
            (lhs.foil?.sortPriority ?? 0) < (rhs.foil?.sortPriority ?? 0)
        }
    }
}

private enum OwnershipUpdateOperation {
    case increment
    case decrement
}
