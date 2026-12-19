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
    // v1.1 sweep scan: continuous session with a confirmation queue.
    private(set) var isSweepMode = false
    private(set) var sweepSession: SweepScanSession?
    private(set) var sweepLocations: [StorageLocation] = []
    private(set) var lastAppliedBatchID: UUID?
    private var deepRepository: (any DeepCollectionRepository)?
    private let deepUseCase = DeepCollectionUseCase()
    private(set) var successMessage: String?
    private(set) var errorMessage: String?

    var manualText = ""

    var isScanningActive: Bool { phase == .scanning }
    var showsManualFallback: Bool { phase == .unavailable || phase == .permissionDenied }

    var selectedMatch: ScannedCardMatch? {
        matches.first { $0.id == selectedMatchID } ?? matches.first
    }

    /// Catalog plus its precomputed scanner index, built once off the
    /// main actor on first use and reused for every recognition frame.
    /// Neither feeds the view directly, so assignments must not
    /// invalidate it.
    @ObservationIgnored private var catalog: [PokemonCard] = []
    @ObservationIgnored private var matchIndex: ScannedCardIndex?
    @ObservationIgnored private var catalogLoadTask: Task<Bool, Never>?
    /// Monotonic recognition counter: matching now runs off the main
    /// actor, so a slower earlier frame must never overwrite the
    /// candidate (or the stable-sighting count) of a newer one.
    @ObservationIgnored private var recognitionGeneration = 0
    /// Generation of a tap-forced recognition still in flight: plain
    /// frames arriving meanwhile do not invalidate the user's tap.
    @ObservationIgnored private var forcedRecognitionGeneration: Int?
    @ObservationIgnored private var manualSearchGeneration = 0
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
        deepRepository: (any DeepCollectionRepository)? = nil,
        startsInSweepMode: Bool = false,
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
        self.deepRepository = deepRepository
        isSweepMode = startsInSweepMode
        self.logger = logger
    }

    /// The view injects the deep-collection repository from the
    /// environment after init (environment is not readable in init).
    func configure(deepRepository: (any DeepCollectionRepository)?) {
        if self.deepRepository == nil {
            self.deepRepository = deepRepository
        }
    }

    /// Resolves availability, asking for camera permission once when the
    /// system has not decided yet. Denied or unsupported devices land on
    /// the manual-search fallback.
    func prepare() async {
        await loadSweepState()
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
        if !force, forcedRecognitionGeneration != nil { return }
        recognitionGeneration += 1
        let generation = recognitionGeneration
        if force { forcedRecognitionGeneration = generation }
        defer {
            if forcedRecognitionGeneration == generation {
                forcedRecognitionGeneration = nil
            }
        }
        let reference = parseUseCase.execute(lines: lines)
        guard !reference.isEmpty, await loadCatalogIfNeeded(), let matchIndex else { return }
        guard generation == recognitionGeneration, phase == .scanning else { return }
        let request = ScannedCardMatchRequest(
            reference: reference, preferredLanguage: preferredLanguage
        )
        let matcher = matchUseCase
        // Must escape @MainActor: matching used to scan (and re-fold) the
        // whole catalog on the main thread for every OCR frame. The index
        // is precomputed, so this is a bucket lookup plus scoring.
        let matchState = PerformanceSignpost.begin("ScannerMatch")
        let found = await Self.matchFrame(request: request, index: matchIndex, using: matcher)
        PerformanceSignpost.end("ScannerMatch", matchState)
        guard !Task.isCancelled, generation == recognitionGeneration, phase == .scanning else { return }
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
        // Invalidate any match still running for the previous card.
        recognitionGeneration += 1
        forcedRecognitionGeneration = nil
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

    // MARK: - Sweep scan (v1.1)

    var canSweep: Bool { deepRepository != nil }

    func setSweepMode(_ enabled: Bool) {
        isSweepMode = enabled && canSweep
    }

    /// Loads locations and resumes the interrupted active session,
    /// if any: the queue survives leaving the sheet/app.
    private func loadSweepState() async {
        guard let deepRepository else { return }
        do {
            sweepLocations = try await deepRepository.locations()
                .filter { !$0.isArchived }
            let sessions = try await deepRepository.sweepSessions()
            sweepSession = sessions.first { $0.status == .active }
            if sweepSession != nil, isSweepMode {
                successMessage = L10n.Deep.Sweep.resume
            }
        } catch {
            logger?.error("Sweep state load failed: \(error)")
        }
    }

    private func persistSweepSession() async {
        guard let deepRepository, let sweepSession else { return }
        do {
            try await deepRepository.saveSweepSession(sweepSession)
        } catch {
            logger?.error("Sweep session save failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }

    /// Confirmation in sweep mode enqueues instead of writing:
    /// duplicates merge into their row and are called out, then
    /// scanning resumes for the next card in the stack.
    func enqueueSelectedForSweep() async {
        guard let match = selectedMatch, canSweep, !isSaving else { return }
        let item = SweepScanItem(
            variantID: match.card.identity.variantID,
            displayName: match.card.name,
            setCode: match.card.setCode,
            collectorNumber: match.card.collectorNumber.full
        )
        let session = sweepSession ?? SweepScanSession()
        sweepSession = deepUseCase.enqueueing(session: session, item: item)
        await persistSweepSession()
        successMessage = L10n.Deep.Sweep.addToQueue
        resumeScanning()
    }

    func setSweepItemStatus(itemID: UUID, status: SweepItemStatus) async {
        guard let sweepSession else { return }
        self.sweepSession = deepUseCase.settingSweepItem(
            session: sweepSession, itemID: itemID, status: status
        )
        await persistSweepSession()
    }

    func setSweepItemQuantity(itemID: UUID, quantity: Int) async {
        guard let sweepSession else { return }
        self.sweepSession = deepUseCase.settingSweepItem(
            session: sweepSession, itemID: itemID, quantity: quantity
        )
        await persistSweepSession()
    }

    func undoLastSweepSighting() async {
        guard let sweepSession else { return }
        self.sweepSession = deepUseCase.undoingLastSweepSighting(session: sweepSession)
        await persistSweepSession()
    }

    func setSweepTarget(
        locationID: UUID?, positionLabel: String, ledgerKind: LedgerEntryKind?
    ) async {
        var session = sweepSession ?? SweepScanSession()
        session.locationID = locationID
        session.positionLabel = positionLabel
        session.ledgerKind = ledgerKind
        session.updatedAt = Date()
        sweepSession = session
        await persistSweepSession()
    }

    /// Applies the confirmed queue as one batch: ownership,
    /// placements into the target place, optional ledger entries.
    /// Undoable as a whole via `undoAppliedSweepBatch`.
    func applySweepSession() async {
        guard let deepRepository, let cardOwnershipRepository,
              let session = sweepSession, !session.confirmedItems.isEmpty,
              !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        let plan = deepUseCase.sweepApplyPlan(session: session)
        do {
            for (variantID, delta) in plan.ownershipDeltas {
                let current = try await cardOwnershipRepository
                    .ownership(for: variantID)?.copiesCount ?? 0
                try await cardOwnershipRepository.save(CardOwnership(
                    variantID: variantID, copiesCount: current + delta
                ))
            }
            let existingPlacements = try await deepRepository.placements()
            for placement in plan.placements {
                let merged = deepUseCase.normalized(
                    existingPlacements.filter { $0.variantID == placement.variantID }
                        + [placement]
                )
                try await deepRepository.savePlacements(
                    merged, for: placement.variantID
                )
            }
            if !plan.ledgerEntries.isEmpty {
                try await deepRepository.appendLedger(plan.ledgerEntries)
            }
            var completed = session
            completed.status = .completed
            completed.appliedBatchID = plan.batchID
            completed.updatedAt = Date()
            sweepSession = completed
            lastAppliedBatchID = plan.batchID
            await persistSweepSession()
            successMessage = L10n.Deep.Sweep.applied
            errorMessage = nil
        } catch {
            logger?.error("Sweep apply failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }

    /// Whole-batch undo: reversal ledger entries (history is never
    /// rewritten), ownership decremented back, placements trimmed,
    /// session reopened so the queue can be fixed and re-applied.
    func undoAppliedSweepBatch() async {
        guard let deepRepository, let cardOwnershipRepository,
              let session = sweepSession,
              let batchID = session.appliedBatchID ?? lastAppliedBatchID,
              !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let batchEntries = try await deepRepository.ledgerEntries()
                .filter { $0.batchID == batchID }
            let undo = deepUseCase.sweepUndoPlan(batchEntries: batchEntries)
            var deltas = undo.ownershipDeltas
            if deltas.isEmpty {
                for item in session.confirmedItems {
                    deltas[item.variantID, default: 0] -= item.quantity
                }
            }
            if !undo.reversals.isEmpty {
                try await deepRepository.appendLedger(undo.reversals)
            }
            let placements = try await deepRepository.placements()
            for (variantID, delta) in deltas {
                let current = try await cardOwnershipRepository
                    .ownership(for: variantID)?.copiesCount ?? 0
                let updated = max(0, current + delta)
                if updated > 0 {
                    try await cardOwnershipRepository.save(CardOwnership(
                        variantID: variantID, copiesCount: updated
                    ))
                } else {
                    try await cardOwnershipRepository.deleteOwnership(for: variantID)
                }
                let trimmed = deepUseCase.trimmedToOwned(
                    placements: placements.filter { $0.variantID == variantID },
                    variantID: variantID, ownedCopies: updated
                )
                try await deepRepository.savePlacements(trimmed, for: variantID)
            }
            var reopened = session
            reopened.status = .active
            reopened.appliedBatchID = nil
            reopened.updatedAt = Date()
            sweepSession = reopened
            lastAppliedBatchID = nil
            await persistSweepSession()
            successMessage = nil
            errorMessage = nil
        } catch {
            logger?.error("Sweep undo failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }

    func discardSweepSession() async {
        guard let deepRepository, let session = sweepSession else { return }
        do {
            try await deepRepository.deleteSweepSession(id: session.id)
            sweepSession = nil
            lastAppliedBatchID = nil
        } catch {
            logger?.error("Sweep discard failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }

    private nonisolated static func matchFrame(
        request: ScannedCardMatchRequest, index: ScannedCardIndex, using matcher: MatchScannedCardUseCase
    ) async -> [ScannedCardMatch] {
        guard !Task.isCancelled else { return [] }
        return matcher.execute(request: request, index: index)
    }

    // MARK: - Manual fallback

    /// Manual search accepts a name, a collector number, or a full printed
    /// code (`OBF 125/197`), reusing the same parser and matcher as OCR.
    func searchManually() async {
        manualSearchGeneration += 1
        let generation = manualSearchGeneration
        let text = manualText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, await loadCatalogIfNeeded(), let matchIndex else {
            guard generation == manualSearchGeneration else { return }
            manualMatches = []
            hasSearchedManually = !text.isEmpty
            return
        }
        let parsed = parseUseCase.execute(lines: [text])
        let reference = parsed.collectorNumerator == nil && parsed.setAbbreviation == nil
            ? ScannedCardReference(nameCandidates: [text], rawLines: [text])
            : parsed
        let request = ScannedCardMatchRequest(
            reference: reference, preferredLanguage: preferredLanguage
        )
        let matcher = matchUseCase
        let found = await Task.detached(priority: .userInitiated) {
            let matches = matcher.execute(request: request, index: matchIndex)
            if matches.isEmpty, reference.collectorNumerator == nil {
                return matcher.substringMatches(for: text, index: matchIndex)
            }
            return matches
        }.value
        guard generation == manualSearchGeneration else { return }
        manualMatches = found
        hasSearchedManually = true
    }

    func selectManualMatch(_ match: ScannedCardMatch) async {
        await presentConfirmation(matches: manualMatches, selectedID: match.id)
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

    /// Loads the catalog and builds its scanner index exactly once;
    /// concurrent recognition frames share the in-flight load instead of
    /// each fetching and indexing the whole catalog. An empty catalog is
    /// not cached, so a scan after the first sync still picks cards up.
    private func loadCatalogIfNeeded() async -> Bool {
        if matchIndex != nil, !catalog.isEmpty { return true }
        if let catalogLoadTask { return await catalogLoadTask.value }
        let task = Task { [weak self] () -> Bool in
            guard let self else { return false }
            defer { catalogLoadTask = nil }
            do {
                let cards = try await cardRepository.cards()
                let indexState = PerformanceSignpost.begin("ScannerIndexBuild")
                let index = await Task.detached(priority: .utility) {
                    ScannedCardIndex(catalog: cards)
                }.value
                PerformanceSignpost.end("ScannerIndexBuild", indexState)
                catalog = cards
                matchIndex = index
                return true
            } catch {
                logger?.error("Scanner catalog load failed: \(error)")
                errorMessage = L10n.CardScanner.loadError
                return false
            }
        }
        catalogLoadTask = task
        return await task.value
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
