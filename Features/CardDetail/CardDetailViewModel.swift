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

        let interval = PerformanceSignpost.begin("CardDetail.Load")
        defer {
            PerformanceSignpost.end("CardDetail.Load", interval)
            isLoading = false
        }
        do {
            let loadedCard = try await cardRepository.card(id: cardID, language: cardLanguage)
            let printings = sortedVariants(knownVariants.isEmpty ? await siblingVariants(of: loadedCard) : knownVariants)
            try Task.checkCancellation()
            card = loadedCard
            variants = printings

            if let cardOwnershipRepository {
                let ids = Set(printings.map(\.identity.variantID)).union([loadedCard.identity.variantID])
                let ownerships = try await cardOwnershipRepository.ownerships(for: ids)
                try Task.checkCancellation()
                ownershipsByVariantID = ownerships.dictionaryByVariantID()
            }
            await loadDeckUsages(for: loadedCard)
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Failed loading card detail \(cardID): \(error)")
            card = nil
            variants = []
            ownershipsByVariantID = [:]
            deckUsages = []
            errorMessage = L10n.CardDetail.loadError
        }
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
        await incrementOwnership(for: variant, language: cardLanguage)
    }

    func decrementOwnership(for variant: PokemonCard) async {
        await decrementOwnership(for: variant, language: cardLanguage)
    }

    func incrementOwnership(for variant: PokemonCard, language: CardLanguage) async {
        await updateOwnership(for: variant, operation: .increment, language: language)
    }

    func decrementOwnership(for variant: PokemonCard, language: CardLanguage) async {
        await updateOwnership(for: variant, operation: .decrement, language: language)
    }

    func copiesCount(for variant: PokemonCard, language: CardLanguage) -> Int {
        ownershipsByVariantID[variant.identity.variantID]?
            .copies(in: language, catalogLanguage: cardLanguage) ?? 0
    }

    /// Languages shown as steppers: catalog + en/ja always, plus any
    /// language already tracked for this printing.
    func ownershipLanguages(for variant: PokemonCard) -> [CardLanguage] {
        var seen: [CardLanguage] = []
        let tracked = ownershipsByVariantID[variant.identity.variantID]?
            .copiesByLanguage.keys.map { CardLanguage(identifier: $0) } ?? []
        for language in [cardLanguage, .english, .japanese] + tracked
        where !seen.contains(language) {
            seen.append(language)
        }
        return seen
    }

    func copiesCount(for variant: PokemonCard) -> Int {
        ownershipsByVariantID[variant.identity.variantID]?.copiesCount ?? 0
    }

    func ownership(for variant: PokemonCard) -> CardOwnership? {
        ownershipsByVariantID[variant.identity.variantID]
    }

    func variantTitle(for variant: PokemonCard) -> String {
        guard let foil = variant.foil else { return "Regular" }
        // Foil type carries the canonical descriptor slug, e.g.
        // "reverse+stamp-30th-pokeday+foil-league".
        return foil.type
            .split(separator: "+")
            .map { part in
                part.split(separator: "-")
                    .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                    .joined(separator: " ")
            }
            .joined(separator: " · ")
    }

    /// Sibling printings from the catalog when the caller did not pass
    /// them (e.g. Search): same set abbreviation + collector number.
    private func siblingVariants(of card: PokemonCard) async -> [PokemonCard] {
        let siblings = try? await cardRepository.cards(
            setAbbreviation: card.setAbbreviation,
            collectorNumber: card.collectorNumber.numerator,
            language: cardLanguage
        )
        let matching = (siblings ?? []).filter {
            $0.setCode == card.setCode
                && $0.collectorNumber.numerator == card.collectorNumber.numerator
        }
        return matching.isEmpty ? [card] : matching
    }

    /// Optimistic stepper: the count (and its badge) move on tap,
    /// persistence writes the absolute target, and a failure rolls
    /// the local count back instead of leaving a phantom copy.
    private func updateOwnership(
        for variant: PokemonCard,
        operation: OwnershipUpdateOperation,
        language: CardLanguage
    ) async {
        guard let cardOwnershipRepository else {
            return
        }
        let variantID = variant.identity.variantID
        let previous = ownershipsByVariantID[variantID]
        let delta = operation == .increment ? 1 : -1
        let updated = (previous ?? CardOwnership(variantID: variantID)).applying(
            delta: delta, language: language, catalogLanguage: cardLanguage
        )
        let target = updated.copiesCount
        guard target != (previous?.copiesCount ?? 0) else { return }
        isUpdatingOwnership = true
        errorMessage = nil
        if target > 0 {
            ownershipsByVariantID[variantID] = updated
        } else {
            ownershipsByVariantID.removeValue(forKey: variantID)
        }
        do {
            if target > 0 {
                try await cardOwnershipRepository.save(updated)
            } else {
                try await cardOwnershipRepository.deleteOwnership(for: variantID)
            }
            await trimPlacements(variantID: variantID, ownedCopies: target)
        } catch {
            if let previous {
                ownershipsByVariantID[variantID] = previous
            } else {
                ownershipsByVariantID.removeValue(forKey: variantID)
            }
            logger?.error("Failed updating ownership for variant \(variantID): \(error)")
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
