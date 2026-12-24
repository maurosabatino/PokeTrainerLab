import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class DeckDetailViewModel {
    private(set) var cardsByVariantID: [String: PokemonCard] = [:]
    private(set) var rotationWarningIDs: Set<PokemonCard.ID> = []
    private(set) var validationIssues: [DeckValidationIssue] = []
    private(set) var gapAnalysis: DeckGapAnalysis?
    private(set) var alternativePrintingsByDeckCardID: [DeckCard.ID: [OwnedAlternativePrinting]] = [:]
    private(set) var handSimulation: HandSimulation?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// Feedback for manual editing (copy limit reached, save failure).
    private(set) var editMessage: String?
    private(set) var isSavingEdit = false
    /// CardTrader Zero completion cost for this deck's gaps, computed
    /// only on explicit user action.
    private(set) var cardTraderCostOutcome: CardTraderDeckCostOutcome?
    private(set) var isCalculatingCardTraderCost = false
    private(set) var cardTraderCostErrorMessage: String?

    /// Catalog search state for the add-card sheet (slice 3.3). Reuses the
    /// same index + filter pipeline as the Search feature.
    var searchText = ""
    var searchCardType: CardType?
    var searchOwnedOnly = false
    private(set) var searchResults: [PokemonCard] = []
    private(set) var isLoadingSearchCatalog = false
    private(set) var searchErrorMessage: String?

    var isSearchActive: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Editing needs a repository to persist to; without one the detail
    /// stays read-only (e.g. previews or callers that cannot save).
    var canEdit: Bool {
        deckRepository != nil
    }

    var format: DeckFormat = .standard {
        didSet { refreshDerivedState() }
    }

    /// Selected card for the draw-probability section, keyed by
    /// `deckLimitID` so equivalent printings count as one card.
    var selectedProbabilityDeckLimitID: String?

    /// Turn convention for the probability section: the first player does
    /// not draw on turn 1 (see `CalculateDrawProbabilityUseCase`).
    var probabilityGoingFirst = true

    private var savedDeck: Deck
    private(set) var editingSession: DeckEditingSession?
    var deck: Deck { editingSession?.draft ?? savedDeck }
    var committedDeck: Deck { savedDeck }
    var isEditing: Bool { editingSession != nil }

    private(set) var cardsBySection: [(section: DeckSection, cards: [DeckCard])] = []

    var relevantGaps: [CardGap] {
        gapAnalysis?.gaps.filter { $0.missing > 0 } ?? []
    }

    private var catalog: [PokemonCard] = []
    @ObservationIgnored private var searchCatalog: [PokemonCard] = []
    @ObservationIgnored private var searchIndex: [PokemonCard.ID: CardSearchIndex] = [:]
    @ObservationIgnored private var searchLegality: BuilderSearchLegality?
    private var deckLegality = DeckPrintingLegality(format: .standard, catalog: [])
    private var ownerships: [CardOwnership] = []
    private(set) var ownershipByVariantID: [String: CardOwnership]?
    private(set) var missingDeckLimitIDs: Set<String> = []
    /// Outstanding card loans (v1.3), loaded by the view from the
    /// league-day store so gap analysis counts what is in hand.
    private var loans: [CardLoan] = []

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    /// Imported ban list, reloaded at each validation so a Settings
    /// import applies without recreating this screen. Nil = no bans.
    private let banListRepository: (any BanListRepository)?
    private let analyzeDeckGapUseCase: AnalyzeDeckGapUseCase
    private let findAlternativePrintingsUseCase: FindOwnedAlternativePrintingsUseCase
    private let exportDeckUseCase: ExportDeckUseCase
    private let calculateDrawProbabilityUseCase: CalculateDrawProbabilityUseCase
    private let simulateHandUseCase: SimulateHandUseCase
    private let editDeckCardsUseCase: EditDeckCardsUseCase
    private let logger: AppLogger?

    init(
        deck: Deck,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        banListRepository: (any BanListRepository)? = nil,
        analyzeDeckGapUseCase: AnalyzeDeckGapUseCase = AnalyzeDeckGapUseCase(),
        findAlternativePrintingsUseCase: FindOwnedAlternativePrintingsUseCase =
            FindOwnedAlternativePrintingsUseCase(),
        exportDeckUseCase: ExportDeckUseCase = ExportDeckUseCase(),
        calculateDrawProbabilityUseCase: CalculateDrawProbabilityUseCase = CalculateDrawProbabilityUseCase(),
        simulateHandUseCase: SimulateHandUseCase = SimulateHandUseCase(),
        editDeckCardsUseCase: EditDeckCardsUseCase = EditDeckCardsUseCase(),
        logger: AppLogger? = nil
    ) {
        self.savedDeck = deck
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.banListRepository = banListRepository
        self.analyzeDeckGapUseCase = analyzeDeckGapUseCase
        self.findAlternativePrintingsUseCase = findAlternativePrintingsUseCase
        self.exportDeckUseCase = exportDeckUseCase
        self.calculateDrawProbabilityUseCase = calculateDrawProbabilityUseCase
        self.simulateHandUseCase = simulateHandUseCase
        self.editDeckCardsUseCase = editDeckCardsUseCase
        self.logger = logger
        selectedProbabilityDeckLimitID = probabilityOptions.first?.deckLimitID
        updateCardsBySection()
    }

    func calculateCardTraderCost(workspace: CardTraderWorkspace?) async {
        guard let workspace, !isCalculatingCardTraderCost else { return }
        let service = CardTraderQuoteService(workspace: workspace)
        guard service.isEnabled else {
            cardTraderCostErrorMessage = L10n.CardTrader.quoteDisabledHint
            return
        }
        isCalculatingCardTraderCost = true
        cardTraderCostErrorMessage = nil
        defer { isCalculatingCardTraderCost = false }
        let lines = relevantGaps.map { gap in
            CardTraderDeckCostRequestLine(
                deckLimitID: gap.deckLimitID, name: gap.name,
                missingCopies: gap.missing,
                reference: representativeCard(for: gap)
                    .map { CardTraderCardReference(card: $0) }
            )
        }
        let outcome = await service.deckCost(lines: lines)
        guard !Task.isCancelled else { return }
        cardTraderCostOutcome = outcome
    }

    private func representativeCard(for gap: CardGap) -> PokemonCard? {
        for deckCard in deck.cards where deckCard.deckLimitID == gap.deckLimitID {
            if let card = cardsByVariantID[deckCard.variantID] {
                return card
            }
        }
        return nil
    }

    func load(loans: [CardLoan] = []) async {
        guard !isLoading, !isEditing else { return }
        self.loans = loans
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let relevantCards = cardRepository.cards(
                variantIDs: Set(deck.cards.map(\.variantID)),
                deckLimitIDs: Set(deck.cards.map(\.deckLimitID)),
                functionalCardIDs: Set(deck.cards.map(\.functionalCardID))
            )
            async let loadedOwnerships = cardOwnershipRepository?.ownerships() ?? []
            let snapshot = try await (relevantCards, loadedOwnerships)
            let wanted = Set(deck.cards.map(\.variantID))
            let archetypes = Set(snapshot.0.lazy.filter { wanted.contains($0.id) }.compactMap { $0.identity.archetypeID })
            let relatedCards = try await cardRepository.cards(matchingArchetypeIDs: archetypes, language: nil)
            try Task.checkCancellation()
            var seen = Set<PokemonCard.ID>()
            catalog = (snapshot.0 + relatedCards).filter { seen.insert($0.id).inserted }
            ownerships = snapshot.1
            ownershipByVariantID = cardOwnershipRepository != nil ? snapshot.1.dictionaryByVariantID() : nil
            cardsByVariantID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            refreshDerivedState()
            simulateHand()
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Failed loading cards for deck \(deck.id): \(error)")
            errorMessage = L10n.Decks.Detail.loadError
        }
    }

    /// One selectable entry per `deckLimitID`, most copies first.
    var probabilityOptions: [DeckProbabilityOption] {
        let grouped = Dictionary(grouping: deck.cards, by: \.deckLimitID)
        return grouped
            .map { deckLimitID, deckCards in
                DeckProbabilityOption(
                    deckLimitID: deckLimitID,
                    name: deckCards.compactMap { cardsByVariantID[$0.variantID]?.name }.first ?? deckLimitID,
                    copies: Int.saturatedSum(deckCards.map { max($0.quantity, 0) })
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

    func exportText(format: DeckExportFormat = .ptcgl) -> String {
        exportDeckUseCase.execute(deck: deck, cardsByVariantID: cardsByVariantID, format: format)
    }

    func isIllegalInCurrentFormat(_ deckCard: DeckCard) -> Bool {
        guard let card = cardsByVariantID[deckCard.variantID] else { return false }
        return deckLegality.isFlagged(card)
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

    // MARK: - Manual editing (slice 3.3)

    func addCard(_ card: PokemonCard) async {
        let expectedFormat = format
        let bans = banListRepository?.banLists ?? .empty
        let index = await searchLegalityIndex(format: expectedFormat, bans: bans)
        guard !Task.isCancelled, format == expectedFormat,
              (banListRepository?.banLists ?? .empty) == bans else { return }
        guard index.isLegal(card) else {
            editMessage = L10n.Decks.Detail.illegal
            return
        }
        await applyEdit(.add(card: card))
    }

    func increment(_ deckCard: DeckCard) async {
        guard canIncrement(deckCard) else { return }
        await applyEdit(.setQuantity(variantID: deckCard.variantID, quantity: deckCard.quantity.saturatedAdding(1)))
    }

    func decrement(_ deckCard: DeckCard) async {
        await applyEdit(.setQuantity(variantID: deckCard.variantID, quantity: deckCard.quantity.saturatedSubtracting(1)))
    }

    func removeCard(_ deckCard: DeckCard) async {
        await applyEdit(.remove(variantID: deckCard.variantID))
    }

    func canAddCopy(of card: PokemonCard) -> Bool {
        editDeckCardsUseCase.canAddCopy(of: card, to: deck)
    }

    func canIncrement(_ deckCard: DeckCard) -> Bool {
        guard let card = cardsByVariantID[deckCard.variantID], deckLegality.isLegal(card) else { return false }
        return editDeckCardsUseCase.canIncrement(deckCard, in: deck, catalog: catalog)
    }

    /// Copies already in the deck for this card, summed by `deckLimitID`.
    func copiesInDeck(of card: PokemonCard) -> Int {
        editDeckCardsUseCase.copiesInDeck(deck, deckLimitID: card.identity.deckLimitID)
    }

    func beginEditing() {
        guard canEdit, !isLoading, !isSavingEdit, editingSession == nil else { return }
        editingSession = DeckEditingSession(deck: savedDeck)
        editMessage = nil
    }

    func cancelEditing() {
        guard !isSavingEdit else { return }
        editingSession = nil
        editMessage = nil
        refreshDerivedState()
        simulateHand()
    }

    func finishEditing() async {
        guard let session = editingSession, let deckRepository, !isSavingEdit else { return }
        if !session.hasChanges {
            editingSession = nil
            return
        }
        isSavingEdit = true
        defer { isSavingEdit = false }
        do {
            // Avoid overwriting a deck changed by another screen or a sync
            // while this draft was open. A failed save keeps the draft intact.
            let latest = try await deckRepository.deck(id: session.original.id)
            guard latest == session.original else {
                if let latest { savedDeck = latest }
                editMessage = L10n.Decks.Builder.editConflict
                return
            }
            try await deckRepository.save(session.draft)
            savedDeck = session.draft
            editingSession = nil
            editMessage = nil
        } catch {
            logger?.error("Failed saving deck draft: \(error)")
            editMessage = L10n.Decks.Builder.saveFailed
        }
    }

    func replacementCandidates(for deckCard: DeckCard) -> [DeckReplacementCandidate] {
        ReplaceDeckPrintingUseCase().candidates(for: deckCard, in: deck, catalog: catalog,
                                               ownership: ownershipByVariantID, loans: loans, legality: deckLegality)
    }

    @discardableResult
    func replacePrinting(source: DeckCard, targetID: String, quantity: Int) -> Bool {
        guard isEditing, !isSavingEdit else { return false }
        let result = ReplaceDeckPrintingUseCase().execute(deck: deck, sourceID: source.id, targetID: targetID,
                                                          quantity: quantity, catalog: catalog, legality: deckLegality)
        switch result {
        case let .updated(updated):
            acceptEdit(updated)
            editMessage = nil
            refreshDerivedState()
            simulateHand()
            return true
        case .copyLimitReached:
            editMessage = L10n.Decks.Builder.copyLimitReached
        default:
            editMessage = L10n.Decks.Builder.replacementInvalid
        }
        return false
    }

    private func acceptEdit(_ updated: Deck) {
        if editingSession != nil { editingSession?.update(updated) }
        else { savedDeck = updated }
    }

    private func applyEdit(_ edit: DeckCardEdit) async {
        guard let deckRepository, !isSavingEdit else { return }
        isSavingEdit = true
        defer { isSavingEdit = false }
        do {
            let additionalCards: [PokemonCard]
            if case let .add(card) = edit,
               cardsByVariantID[card.id] == nil || !deck.cards.contains(where: { $0.deckLimitID == card.identity.deckLimitID }) {
                additionalCards = try await cardRepository.cards(
                    variantIDs: [card.id], deckLimitIDs: [card.identity.deckLimitID],
                    functionalCardIDs: [card.identity.functionalCardID]
                ) + (try await cardRepository.cards(
                    matchingArchetypeIDs: Set([card.identity.archetypeID].compactMap { $0 }), language: card.language
                )) + [card]
            } else {
                additionalCards = []
            }
            let result: DeckEditResult
            if isEditing {
                result = editDeckCardsUseCase.execute(deck: deck, edit: edit, catalog: catalog)
            } else {
                result = try await editDeckCardsUseCase.execute(deck: deck, edit: edit, catalog: catalog, repository: deckRepository)
            }
            switch result {
            case let .updated(updatedDeck):
                acceptEdit(updatedDeck)
                for card in additionalCards where cardsByVariantID[card.id] == nil {
                    cardsByVariantID[card.id] = card
                    catalog.append(card)
                }
                editMessage = nil
                refreshDerivedState()
                simulateHand()
            case .unsupportedCatalog:
                editMessage = L10n.Decks.Detail.illegal
            case .copyLimitReached:
                editMessage = L10n.Decks.Builder.copyLimitReached
            case .cardNotInDeck:
                // Row already gone (e.g. double swipe): nothing to do.
                editMessage = nil
            }
        } catch {
            logger?.error("Failed saving deck edit for deck \(deck.id): \(error)")
            editMessage = L10n.Decks.Builder.saveFailed
        }
    }

    private func refreshDerivedState() {
        let bans = banListRepository?.banLists ?? .empty
        let legality = DeckPrintingLegality(format: format, bans: bans.banList(for: format), catalog: catalog)
        deckLegality = legality
        revalidate(bans: bans)
        gapAnalysis = analyzeDeckGapUseCase.execute(
            deck: deck,
            ownerships: ownerships,
            cardsByVariantID: cardsByVariantID,
            loans: loans, legality: legality
        )
        missingDeckLimitIDs = Set(relevantGaps.map(\.deckLimitID))
        // Duplicate DeckCard ids (corrupted/restored deck) must not
        // trap here: first entry wins, like the catalog dictionary.
        alternativePrintingsByDeckCardID = Dictionary(
            findAlternativePrintingsUseCase.execute(
                deck: deck,
                ownerships: ownerships,
                cardsByVariantID: cardsByVariantID, legality: legality
            ).map { ($0.deckCardID, $0.alternatives) },
            uniquingKeysWith: { first, _ in first }
        )
        if !probabilityOptions.contains(where: { $0.deckLimitID == selectedProbabilityDeckLimitID }) {
            selectedProbabilityDeckLimitID = probabilityOptions.first?.deckLimitID
        }
        updateCardsBySection()
    }

    private func revalidate(bans: FormatBanLists) {
        validationIssues = ValidateDeckUseCase(banLists: bans)
            .execute(deck: deck, catalog: catalog, format: format)
        let report = DetectDeckRotationUseCase().execute(
            deck: deck,
            cardsByVariantID: cardsByVariantID,
            format: format,
            rotatingSoonMarks: DeckFormat.nextRotationMarks,
            catalog: catalog
        )
        rotationWarningIDs = Set(report.alerts.lazy.filter { $0.severity == .rotatingSoon }.map(\.variantID))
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

extension DeckDetailViewModel {
    /// Keep printing-level ownership distinct from playable copies pooled across functional equivalents.
    func ownedCopies(for variantID: String, catalogLanguage: CardLanguage? = nil) -> Int? {
        ownershipByVariantID.map { rows in
            guard let language = catalogLanguage ?? cardsByVariantID[variantID]?.language else { return 0 }
            return rows[variantID]?.internationalDeckCopies(catalogLanguage: language) ?? 0
        }
    }

    func copiesOfPrinting(_ variantID: String) -> Int {
        Int.saturatedSum(deck.cards.lazy.filter { $0.variantID == variantID }.map(\.quantity))
    }

    // MARK: - Catalog search

    func loadSearchCatalog() async {
        guard searchCatalog.isEmpty, !isLoadingSearchCatalog else { return }
        isLoadingSearchCatalog = true
        searchErrorMessage = nil
        defer { isLoadingSearchCatalog = false }
        do {
            let snapshot = try await cardRepository.searchCatalog()
            try Task.checkCancellation()
            searchCatalog = snapshot.cards
            searchLegality = nil
            searchIndex = snapshot.index
            await updateSearchResults(debounce: false)
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Failed loading deck card search: \(error)")
            searchErrorMessage = L10n.Decks.Detail.loadError
        }
    }

    var builderSearchRequest: BuilderSearchRequest {
        BuilderSearchRequest(query: searchText, cardType: searchCardType, ownedOnly: searchOwnedOnly, format: format)
    }

    func updateSearchResults(debounce: Bool = true) async {
        let request = builderSearchRequest
        guard isSearchActive, !searchIndex.isEmpty else {
            searchResults = []
            return
        }
        if debounce {
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        }
        let ownedRows = request.ownedOnly ? (ownershipByVariantID ?? [:]) : nil
        let bans = banListRepository?.banLists ?? .empty
        let legality = await searchLegalityIndex(format: request.format, bans: bans)
        guard !Task.isCancelled, request == builderSearchRequest else { return }
        let output = await Self.search(
            cards: searchCatalog, index: searchIndex, request: request,
            ownedRows: ownedRows, legality: legality
        )
        guard !Task.isCancelled, request == builderSearchRequest, let output else { return }
        searchResults = output.cards
    }

    private func searchLegalityIndex(format: DeckFormat, bans: FormatBanLists) async -> DeckPrintingLegality {
        if let searchLegality, searchLegality.format == format, searchLegality.bans == bans {
            return searchLegality.index
        }
        let source = searchCatalog
        let index = await Self.buildLegalityIndex(format: format, bans: bans, catalog: source)
        if !Task.isCancelled, self.format == format, !source.isEmpty {
            searchLegality = BuilderSearchLegality(format: format, bans: bans, index: index)
        }
        return index
    }

    @concurrent
    private nonisolated static func buildLegalityIndex(
        format: DeckFormat, bans: FormatBanLists, catalog: [PokemonCard]
    ) async -> DeckPrintingLegality {
        DeckPrintingLegality(format: format, bans: bans.banList(for: format), catalog: catalog)
    }

    @concurrent
    private nonisolated static func search(
        cards: [PokemonCard], index: [PokemonCard.ID: CardSearchIndex], request: BuilderSearchRequest,
        ownedRows: [String: CardOwnership]?, legality: DeckPrintingLegality
    ) async -> FilterCardsUseCase.Output? {
        let available = ownedRows.map { rows in
            cards.filter { (rows[$0.id]?.internationalDeckCopies(catalogLanguage: $0.language) ?? 0) > 0 }
        } ?? cards
        let filter = CardFilter(query: request.query, cardTypes: request.cardType.map { Set([$0]) } ?? [])
        return FilterCardsUseCase().execute(cards: available, index: index, filter: filter, limit: 50) {
            legality.isLegal($0)
        }
    }
}

struct BuilderSearchRequest: Hashable, Sendable {
    let query: String
    let cardType: CardType?
    let ownedOnly: Bool
    let format: DeckFormat
}

private struct BuilderSearchLegality {
    let format: DeckFormat
    let bans: FormatBanLists
    let index: DeckPrintingLegality
}
