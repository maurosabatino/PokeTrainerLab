import Foundation
import Observation
import PokeTrainerLabDomain

/// Drives the card scanner sheet. Recognition only ever produces
/// *proposals*: a card reaches the collection or a deck exclusively from
/// the explicit confirmation actions below, never automatically.
@Observable
@MainActor
final class CardScannerViewModel {
    enum Phase: Equatable {
        case checking
        case scanning
        case confirming
        case unavailable
        case permissionDenied
    }

    private(set) var phase: Phase = .checking
    /// Matches awaiting user confirmation.
    private(set) var matches: [ScannedCardMatch] = []
    private(set) var selectedMatchID: String?
    /// Latest recognized candidate while still scanning, before it is
    /// stable enough (or tapped) to move to confirmation.
    private(set) var candidateMatches: [ScannedCardMatch] = []
    private(set) var decks: [Deck] = []
    private(set) var manualMatches: [ScannedCardMatch] = []
    private(set) var hasSearchedManually = false
    private(set) var isSaving = false
    private(set) var successMessage: String?
    private(set) var errorMessage: String?

    var manualText = ""

    var isScanningActive: Bool { phase == .scanning }
    var showsManualFallback: Bool { phase == .unavailable || phase == .permissionDenied }

    var selectedMatch: ScannedCardMatch? {
        matches.first { $0.id == selectedMatchID } ?? matches.first
    }

    private var catalog: [PokemonCard] = []
    private var pendingTopMatchID: String?
    private var pendingSightings = 0

    /// The same top match must be recognized twice in a row before the
    /// confirmation appears, so a single misread frame cannot hijack the
    /// sheet. Tapping the recognized text (or the candidate button)
    /// confirms immediately instead.
    private let requiredStableSightings = 2

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let preferredLanguage: CardLanguage?
    private let availabilityProvider: CardScannerAvailabilityProviding
    private let parseUseCase: ParseScannedCardTextUseCase
    private let matchUseCase: MatchScannedCardUseCase
    private let updateOwnershipUseCase: UpdateCardOwnershipUseCase
    private let editDeckCardsUseCase: EditDeckCardsUseCase
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        preferredLanguage: CardLanguage? = nil,
        availabilityProvider: CardScannerAvailabilityProviding = LiveCardScannerAvailabilityProvider(),
        parseUseCase: ParseScannedCardTextUseCase = ParseScannedCardTextUseCase(),
        matchUseCase: MatchScannedCardUseCase = MatchScannedCardUseCase(),
        updateOwnershipUseCase: UpdateCardOwnershipUseCase = UpdateCardOwnershipUseCase(),
        editDeckCardsUseCase: EditDeckCardsUseCase = EditDeckCardsUseCase(),
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.preferredLanguage = preferredLanguage
        self.availabilityProvider = availabilityProvider
        self.parseUseCase = parseUseCase
        self.matchUseCase = matchUseCase
        self.updateOwnershipUseCase = updateOwnershipUseCase
        self.editDeckCardsUseCase = editDeckCardsUseCase
        self.logger = logger
    }

    /// Resolves availability, asking for camera permission once when the
    /// system has not decided yet. Denied or unsupported devices land on
    /// the manual-search fallback.
    func prepare() async {
        switch availabilityProvider.availability() {
        case .available:
            phase = .scanning
        case .unsupported:
            phase = .unavailable
        case .permissionDenied:
            phase = .permissionDenied
        case .permissionNotDetermined:
            let granted = await availabilityProvider.requestPermission()
            phase = granted && availabilityProvider.availability() == .available
                ? .scanning
                : .permissionDenied
        }
    }

    /// Called by the VisionKit representable with the currently recognized
    /// text lines. `force` is set when the user taps recognized text.
    func handleRecognizedLines(_ lines: [String], force: Bool = false) async {
        guard phase == .scanning else { return }
        let reference = parseUseCase.execute(lines: lines)
        guard !reference.isEmpty, await loadCatalogIfNeeded() else { return }
        let found = matchUseCase.execute(
            request: ScannedCardMatchRequest(reference: reference, preferredLanguage: preferredLanguage),
            catalog: catalog
        )
        guard phase == .scanning else { return }
        guard let top = found.first else {
            candidateMatches = []
            pendingTopMatchID = nil
            pendingSightings = 0
            return
        }
        candidateMatches = found
        if pendingTopMatchID == top.id {
            pendingSightings += 1
        } else {
            pendingTopMatchID = top.id
            pendingSightings = 1
        }
        if force || pendingSightings >= requiredStableSightings {
            await presentConfirmation(matches: found, selectedID: top.id)
        }
    }

    /// The user explicitly accepted the candidate shown while scanning.
    func useCandidate() async {
        guard phase == .scanning, let top = candidateMatches.first else { return }
        await presentConfirmation(matches: candidateMatches, selectedID: top.id)
    }

    func selectMatch(id: String) {
        selectedMatchID = id
        successMessage = nil
    }

    /// Back to the camera (or to the fallback) to scan another card.
    func resumeScanning() {
        matches = []
        selectedMatchID = nil
        candidateMatches = []
        pendingTopMatchID = nil
        pendingSightings = 0
        errorMessage = nil
        phase = availabilityProvider.availability() == .available ? .scanning : .unavailable
    }

    /// The scanner controller failed to start (device-only feature):
    /// degrade to manual search instead of leaving a frozen preview.
    func markScannerUnavailable() {
        guard phase == .scanning else { return }
        logger?.warning("DataScannerViewController failed to start; manual fallback shown")
        phase = .unavailable
    }

    // MARK: - Confirmation actions (the only writes)

    func addSelectedToCollection() async {
        guard let match = selectedMatch, let cardOwnershipRepository, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await updateOwnershipUseCase.increment(
                variantID: match.card.identity.variantID,
                repository: cardOwnershipRepository
            )
            successMessage = L10n.CardScanner.addedToCollection(cardName: match.card.name)
            errorMessage = nil
        } catch {
            logger?.error("Scanner add to collection failed for \(match.card.id): \(error)")
            errorMessage = L10n.CardScanner.saveError
        }
    }

    func addSelectedToDeck(_ deck: Deck) async {
        guard let match = selectedMatch, let deckRepository, !isSaving else { return }
        guard await loadCatalogIfNeeded() else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let result = try await editDeckCardsUseCase.execute(
                deck: deck,
                edit: .add(card: match.card),
                catalog: catalog,
                repository: deckRepository
            )
            switch result {
            case let .updated(updatedDeck):
                decks = decks.map { $0.id == updatedDeck.id ? updatedDeck : $0 }
                successMessage = L10n.CardScanner.addedToDeck(
                    cardName: match.card.name,
                    deckName: updatedDeck.name
                )
                errorMessage = nil
            case .copyLimitReached:
                errorMessage = L10n.CardScanner.copyLimit
            case .cardNotInDeck:
                errorMessage = L10n.CardScanner.saveError
            }
        } catch {
            logger?.error("Scanner add to deck \(deck.id) failed for \(match.card.id): \(error)")
            errorMessage = L10n.CardScanner.saveError
        }
    }

    // MARK: - Manual fallback

    /// Manual search accepts a name, a collector number, or a full printed
    /// code (`OBF 125/197`), reusing the same parser and matcher as OCR.
    func searchManually() async {
        let text = manualText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, await loadCatalogIfNeeded() else {
            manualMatches = []
            hasSearchedManually = !text.isEmpty
            return
        }
        let parsed = parseUseCase.execute(lines: [text])
        let reference = parsed.collectorNumerator == nil && parsed.setAbbreviation == nil
            ? ScannedCardReference(nameCandidates: [text], rawLines: [text])
            : parsed
        var found = matchUseCase.execute(
            request: ScannedCardMatchRequest(reference: reference, preferredLanguage: preferredLanguage),
            catalog: catalog
        )
        if found.isEmpty, reference.collectorNumerator == nil {
            found = substringMatches(for: text)
        }
        manualMatches = found
        hasSearchedManually = true
    }

    func selectManualMatch(_ match: ScannedCardMatch) async {
        await presentConfirmation(matches: manualMatches, selectedID: match.id)
    }

    private func substringMatches(for text: String) -> [ScannedCardMatch] {
        let needle = text.normalizedForSearch
        guard needle.count >= 2 else { return [] }
        return catalog
            .filter { $0.name.normalizedForSearch.contains(needle) }
            .sorted { $0.name < $1.name }
            .prefix(12)
            .map { ScannedCardMatch(card: $0, confidence: .nameOnly) }
    }

    // MARK: - Loading

    private func presentConfirmation(matches: [ScannedCardMatch], selectedID: String) async {
        self.matches = matches
        selectedMatchID = selectedID
        candidateMatches = []
        pendingTopMatchID = nil
        pendingSightings = 0
        successMessage = nil
        errorMessage = nil
        phase = .confirming
        await loadDecks()
    }

    private func loadCatalogIfNeeded() async -> Bool {
        guard catalog.isEmpty else { return true }
        do {
            catalog = try await cardRepository.cards()
            return true
        } catch {
            logger?.error("Scanner catalog load failed: \(error)")
            errorMessage = L10n.CardScanner.loadError
            return false
        }
    }

    private func loadDecks() async {
        guard let deckRepository else {
            decks = []
            return
        }
        do {
            decks = try await deckRepository.decks().sorted { $0.name < $1.name }
        } catch {
            logger?.error("Scanner deck load failed: \(error)")
            decks = []
        }
    }
}
