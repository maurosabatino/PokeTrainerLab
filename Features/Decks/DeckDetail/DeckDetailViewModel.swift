import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class DeckDetailViewModel {
    private(set) var cardsByVariantID: [String: PokemonCard] = [:]
    private(set) var validationIssues: [DeckValidationIssue] = []
    private(set) var gapAnalysis: DeckGapAnalysis?
    private(set) var alternativePrintingsByDeckCardID: [DeckCard.ID: [OwnedAlternativePrinting]] = [:]
    private(set) var handSimulation: HandSimulation?
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    var format: DeckFormat = .standard {
        didSet { revalidate() }
    }

    /// Selected card for the draw-probability section, keyed by
    /// `deckLimitID` so equivalent printings count as one card.
    var selectedProbabilityDeckLimitID: String?

    /// Turn convention for the probability section: the first player does
    /// not draw on turn 1 (see `CalculateDrawProbabilityUseCase`).
    var probabilityGoingFirst = true

    let deck: Deck

    var isValid: Bool {
        validationIssues.isEmpty
    }

    private(set) var cardsBySection: [(section: DeckSection, cards: [DeckCard])] = []

    var relevantGaps: [CardGap] {
        gapAnalysis?.gaps.filter { $0.missing > 0 } ?? []
    }

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let validateDeckUseCase: ValidateDeckUseCase
    private let analyzeDeckGapUseCase: AnalyzeDeckGapUseCase
    private let findAlternativePrintingsUseCase: FindOwnedAlternativePrintingsUseCase
    private let exportDeckUseCase: ExportDeckUseCase
    private let calculateDrawProbabilityUseCase: CalculateDrawProbabilityUseCase
    private let simulateHandUseCase: SimulateHandUseCase
    private let logger: AppLogger?

    init(
        deck: Deck,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        validateDeckUseCase: ValidateDeckUseCase = ValidateDeckUseCase(),
        analyzeDeckGapUseCase: AnalyzeDeckGapUseCase = AnalyzeDeckGapUseCase(),
        findAlternativePrintingsUseCase: FindOwnedAlternativePrintingsUseCase =
            FindOwnedAlternativePrintingsUseCase(),
        exportDeckUseCase: ExportDeckUseCase = ExportDeckUseCase(),
        calculateDrawProbabilityUseCase: CalculateDrawProbabilityUseCase = CalculateDrawProbabilityUseCase(),
        simulateHandUseCase: SimulateHandUseCase = SimulateHandUseCase(),
        logger: AppLogger? = nil
    ) {
        self.deck = deck
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.validateDeckUseCase = validateDeckUseCase
        self.analyzeDeckGapUseCase = analyzeDeckGapUseCase
        self.findAlternativePrintingsUseCase = findAlternativePrintingsUseCase
        self.exportDeckUseCase = exportDeckUseCase
        self.calculateDrawProbabilityUseCase = calculateDrawProbabilityUseCase
        self.simulateHandUseCase = simulateHandUseCase
        self.logger = logger
        selectedProbabilityDeckLimitID = probabilityOptions.first?.deckLimitID
        updateCardsBySection()
    }

    func load() async {
        isLoading = true
        errorMessage = nil

        do {
            async let catalogTask = cardRepository.cards()
            async let ownershipsTask = cardOwnershipRepository?.ownerships() ?? []

            let catalog = try await catalogTask
            let ownerships = try await ownershipsTask

            cardsByVariantID = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
            validationIssues = validateDeckUseCase.execute(deck: deck, catalog: catalog, format: format)
            gapAnalysis = analyzeDeckGapUseCase.execute(
                deck: deck,
                ownerships: ownerships,
                cardsByVariantID: cardsByVariantID
            )
            alternativePrintingsByDeckCardID = Dictionary(
                uniqueKeysWithValues: findAlternativePrintingsUseCase.execute(
                    deck: deck,
                    ownerships: ownerships,
                    cardsByVariantID: cardsByVariantID
                ).map { ($0.deckCardID, $0.alternatives) }
            )
            updateCardsBySection()
            simulateHand()
        } catch {
            logger?.error("Failed loading catalog for deck \(deck.id): \(error)")
            errorMessage = L10n.Decks.Detail.loadError
        }

        isLoading = false
    }

    /// One selectable entry per `deckLimitID`, most copies first.
    var probabilityOptions: [DeckProbabilityOption] {
        let grouped = Dictionary(grouping: deck.cards, by: \.deckLimitID)
        return grouped
            .map { deckLimitID, deckCards in
                DeckProbabilityOption(
                    deckLimitID: deckLimitID,
                    name: deckCards.compactMap { cardsByVariantID[$0.variantID]?.name }.first ?? deckLimitID,
                    copies: deckCards.reduce(0) { $0 + max($1.quantity, 0) }
                )
            }
            .sorted {
                if $0.copies != $1.copies { return $0.copies > $1.copies }
                return $0.name < $1.name
            }
    }

    var selectedProbabilityBreakdown: DrawProbabilityBreakdown? {
        guard let selectedProbabilityDeckLimitID else { return nil }
        return calculateDrawProbabilityUseCase.breakdown(
            deck: deck,
            deckLimitID: selectedProbabilityDeckLimitID
        )
    }

    /// Shuffles the deck and draws a fresh opening hand. Each call is a new
    /// shuffle, so tapping again re-runs the simulation.
    func simulateHand() {
        handSimulation = simulateHandUseCase.execute(deck: deck, cardsByVariantID: cardsByVariantID)
    }

    /// Draws the next card from the shuffled deck, as at the start of a turn.
    func drawNextCard() {
        handSimulation = handSimulation?.drawingNext()
    }

    func exportText() -> String {
        exportDeckUseCase.execute(deck: deck, cardsByVariantID: cardsByVariantID)
    }

    func isIllegalInCurrentFormat(_ deckCard: DeckCard) -> Bool {
        guard format == .standard,
              let card = cardsByVariantID[deckCard.variantID],
              card.energyDetails?.kind != .basic
        else { return false }
        return !DeckFormat.standardLegalMarks.contains(card.regulationMark ?? "")
    }

    func alternativePrintings(for deckCard: DeckCard) -> [OwnedAlternativePrinting] {
        alternativePrintingsByDeckCardID[deckCard.id] ?? []
    }

    func cardName(_ deckCard: DeckCard) -> String {
        cardsByVariantID[deckCard.variantID]?.name ?? deckCard.variantID
    }

    func setCode(_ deckCard: DeckCard) -> String {
        cardsByVariantID[deckCard.variantID]?.setAbbreviation ?? ""
    }

    func collectorNumber(_ deckCard: DeckCard) -> String {
        cardsByVariantID[deckCard.variantID]?.collectorNumber.full ?? ""
    }

    private func revalidate() {
        guard !cardsByVariantID.isEmpty else { return }
        let catalog = Array(cardsByVariantID.values)
        validationIssues = validateDeckUseCase.execute(deck: deck, catalog: catalog, format: format)
    }

    private func updateCardsBySection() {
        let sectionOrder: [DeckSection] = [.pokemon, .trainer, .energy, .unknown]
        cardsBySection = sectionOrder.compactMap { section in
            let cards = deck.cards.filter { $0.section == section }
            guard !cards.isEmpty else { return nil }
            return (section: section, cards: cards.sorted { cardName($0) < cardName($1) })
        }
    }
}

/// Selectable card for the draw-probability section of deck detail.
struct DeckProbabilityOption: Identifiable, Hashable {
    let deckLimitID: String
    let name: String
    let copies: Int

    var id: String { deckLimitID }
}
