import Foundation

@MainActor
final class DeckDetailViewModel: ObservableObject {
    @Published private(set) var cardsByVariantID: [String: PokemonCard] = [:]
    @Published private(set) var validationIssues: [DeckValidationIssue] = []
    @Published private(set) var gapAnalysis: DeckGapAnalysis?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    @Published var format: DeckFormat = .standard {
        didSet { revalidate() }
    }

    let deck: Deck

    var isValid: Bool {
        validationIssues.isEmpty
    }

    var cardsBySection: [(section: DeckSection, cards: [DeckCard])] {
        let sectionOrder: [DeckSection] = [.pokemon, .trainer, .energy, .unknown]
        return sectionOrder.compactMap { section in
            let cards = deck.cards.filter { $0.section == section }
            guard !cards.isEmpty else { return nil }
            return (section: section, cards: cards.sorted { cardName($0) < cardName($1) })
        }
    }

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let validateDeckUseCase: ValidateDeckUseCase
    private let analyzeDeckGapUseCase: AnalyzeDeckGapUseCase
    private let exportDeckUseCase: ExportDeckUseCase
    private let logger: AppLogger?

    init(
        deck: Deck,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        validateDeckUseCase: ValidateDeckUseCase = ValidateDeckUseCase(),
        analyzeDeckGapUseCase: AnalyzeDeckGapUseCase = AnalyzeDeckGapUseCase(),
        exportDeckUseCase: ExportDeckUseCase = ExportDeckUseCase(),
        logger: AppLogger? = nil
    ) {
        self.deck = deck
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.validateDeckUseCase = validateDeckUseCase
        self.analyzeDeckGapUseCase = analyzeDeckGapUseCase
        self.exportDeckUseCase = exportDeckUseCase
        self.logger = logger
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
        } catch {
            logger?.error("Failed loading catalog for deck \(deck.id): \(error)")
            errorMessage = "Non riesco a caricare le carte del mazzo."
        }

        isLoading = false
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

    func cardName(_ deckCard: DeckCard) -> String {
        cardsByVariantID[deckCard.variantID]?.name ?? deckCard.variantID
    }

    func setCode(_ deckCard: DeckCard) -> String {
        cardsByVariantID[deckCard.variantID]?.setCode ?? ""
    }

    func collectorNumber(_ deckCard: DeckCard) -> String {
        cardsByVariantID[deckCard.variantID]?.collectorNumber.full ?? ""
    }

    private func revalidate() {
        guard !cardsByVariantID.isEmpty else { return }
        let catalog = Array(cardsByVariantID.values)
        validationIssues = validateDeckUseCase.execute(deck: deck, catalog: catalog, format: format)
    }
}
