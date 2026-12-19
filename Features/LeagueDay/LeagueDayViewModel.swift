import Foundation
import Observation
import PokeTrainerLabDomain

/// League day (v1.3): tournament mode with a locked deck variant,
/// manual Championship Points register and lent/borrowed cards.
/// Everything is local and offline: rounds persist on every tap and
/// feed the existing match tracker, so per-variant statistics include
/// real tournament games without any network.
@Observable
@MainActor
final class LeagueDayViewModel {
    private(set) var sessions: [LeagueDaySession] = []
    private(set) var championshipPoints: [ChampionshipPointsEntry] = []
    private(set) var loans: [CardLoan] = []
    private(set) var decks: [Deck] = []
    private(set) var variants: [DeckVariant] = []
    private(set) var events: [PersonalEvent] = []
    private struct CardSearchEntry: Sendable {
        let card: CardSummary
        let foldedName: String
    }

    private var cardSearchIndex: [CardSearchEntry] = []
    var cardSearchIndexCount: Int { cardSearchIndex.count }
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// A round result is saved locally but could not be written to the
    /// match tracker (archive unavailable). The day keeps working;
    /// the next edit of that round retries the sync.
    private(set) var matchSyncFailed = false

    private let repository: LeagueDayRepository
    private let deckRepository: DeckRepository
    private let variantRepository: DeckVariantRepository?
    private let matchRepository: MatchRecordRepository?
    private let personalEventRepository: PersonalEventRepository
    private let cardRepository: CardRepository?
    private let logger: AppLogger?
    private let summarizeUseCase = SummarizeLeagueDayUseCase()
    private let totalsUseCase = ChampionshipPointsTotalsUseCase()

    init(
        repository: LeagueDayRepository,
        deckRepository: DeckRepository,
        variantRepository: DeckVariantRepository? = nil,
        matchRepository: MatchRecordRepository? = nil,
        personalEventRepository: PersonalEventRepository,
        cardRepository: CardRepository? = nil,
        logger: AppLogger? = nil
    ) {
        self.repository = repository
        self.deckRepository = deckRepository
        self.variantRepository = variantRepository
        self.matchRepository = matchRepository
        self.personalEventRepository = personalEventRepository
        self.cardRepository = cardRepository
        self.logger = logger
    }

    convenience init(workspace: LeagueDayWorkspace) {
        self.init(
            repository: workspace.repository,
            deckRepository: workspace.deckRepository,
            variantRepository: workspace.variantRepository,
            matchRepository: workspace.matchRepository,
            personalEventRepository: workspace.personalEventRepository,
            cardRepository: workspace.cardRepository,
            logger: workspace.logger
        )
    }

    // MARK: - Derived state

    var activeSession: LeagueDaySession? {
        sessions.first { $0.isActive }
    }

    var pastSessions: [LeagueDaySession] {
        sessions.filter { !$0.isActive }
    }

    var seasonTotals: [ChampionshipSeasonTotal] {
        totalsUseCase.execute(entries: championshipPoints)
    }

    /// Season label to prefill in the CP editor: the most recent one
    /// used, never a guessed official season.
    var lastSeason: String {
        championshipPoints.max { $0.date < $1.date }?.season ?? ""
    }

    /// Return checklist: overdue first, then nearest expected return,
    /// then oldest loan. Fully returned loans sink to their own list.
    var outstandingLoans: [CardLoan] {
        let now = Date()
        return loans
            .filter { $0.outstandingQuantity > 0 }
            .sorted { lhs, rhs in
                let lhsOverdue = lhs.isOverdue(now: now)
                let rhsOverdue = rhs.isOverdue(now: now)
                if lhsOverdue != rhsOverdue { return lhsOverdue }
                switch (lhs.expectedReturnAt, rhs.expectedReturnAt) {
                case let (lhsDate?, rhsDate?) where lhsDate != rhsDate:
                    return lhsDate < rhsDate
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    return lhs.lentAt < rhs.lentAt
                }
            }
    }

    var returnedLoans: [CardLoan] {
        loans.filter(\.isFullyReturned)
            .sorted { ($0.returnedAt ?? .distantPast) > ($1.returnedAt ?? .distantPast) }
    }

    /// Calendar events a day can start from: today and upcoming.
    var startableEvents: [PersonalEvent] {
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        return events.filter { $0.startsAt > cutoff }
            .sorted { $0.startsAt < $1.startsAt }
    }

    func variants(for deckID: Deck.ID) -> [DeckVariant] {
        variants
            .filter { $0.deckID == deckID && !$0.isArchived }
            .sorted {
                if $0.isCurrent != $1.isCurrent { return $0.isCurrent }
                return $0.createdAt > $1.createdAt
            }
    }

    func session(id: UUID) -> LeagueDaySession? {
        sessions.first { $0.id == id }
    }

    func summary(for session: LeagueDaySession) -> LeagueDaySummary {
        summarizeUseCase.execute(session: session)
    }

    /// Catalog search for the loan card picker, over the lightweight
    /// summaries. One row per printing; empty query, no rows.
    func searchCards(query: String) async -> [CardSummary] {
        let needle = query.normalizedForSearch
        guard needle.count >= 2 else { return [] }
        return await Self.filterCards(cardSearchIndex, needle: needle)
    }

    private nonisolated static func filterCards(_ index: [CardSearchEntry], needle: String) async -> [CardSummary] {
        var seen: Set<String> = []
        var results: [CardSummary] = []
        for (offset, item) in index.enumerated() {
            if offset.isMultiple(of: 512), Task.isCancelled { return [] }
            guard item.foldedName.contains(needle), seen.insert(item.card.id).inserted else { continue }
            results.append(item.card)
            if results.count == 30 { break }
        }
        return results.sorted { $0.name < $1.name }
    }

    // MARK: - Loading

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let store = try await repository.store()
            sessions = store.sessions.sorted { $0.startedAt > $1.startedAt }
            championshipPoints = store.championshipPoints.sorted { $0.date > $1.date }
            loans = store.loans
            decks = try await deckRepository.decks().sorted { $0.name < $1.name }
            events = try await personalEventRepository.events()
            if let variantRepository {
                variants = try await variantRepository.allVariants()
            }
            errorMessage = nil
        } catch {
            logger?.error("Failed loading league day: \(error)")
            errorMessage = L10n.LeagueDay.loadError
        }
    }

    /// Summaries load lazily: only the loan editor needs the catalog.
    func loadCardSummaries() async {
        guard cardSearchIndex.isEmpty, let cardRepository else { return }
        do {
            let cards = try await cardRepository.cardSummaries()
            let index = try await Self.makeCardIndex(cards)
            try Task.checkCancellation()
            cardSearchIndex = index
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Failed loading catalog summaries for loans: \(error)")
            errorMessage = L10n.LeagueDay.loadError
        }
    }

    private nonisolated static func makeCardIndex(_ cards: [CardSummary]) async throws -> [CardSearchEntry] {
        try cards.enumerated().map { index, card in
            if index.isMultiple(of: 512) { try Task.checkCancellation() }
            return CardSearchEntry(card: card, foldedName: card.name.normalizedForSearch)
        }
    }

    // MARK: - Tournament mode

    /// Starts a day and locks the variant being played. With no
    /// explicit variant, the deck's current variant is locked; a deck
    /// without variants gets its current list snapshotted as `v1`
    /// first, exactly like the match tracker does. One active day at
    /// a time: a second start is refused, never silently merged.
    func startSession(
        title: String,
        deck: Deck,
        variant: DeckVariant?,
        event: PersonalEvent?,
        format: DeckFormat
    ) async -> LeagueDaySession? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return nil }
        guard activeSession == nil else {
            errorMessage = L10n.LeagueDay.activeExists
            return nil
        }
        guard let lockedVariant = await resolveLockedVariant(deck: deck, selected: variant) else {
            errorMessage = L10n.LeagueDay.variantUnavailable
            return nil
        }
        let session = LeagueDaySession(
            personalEventID: event?.id,
            title: trimmedTitle,
            deckID: deck.id,
            deckName: deck.name,
            deckVariantID: lockedVariant.id,
            variantName: lockedVariant.name,
            variantContentHash: lockedVariant.contentHash,
            format: format
        )
        guard await persist(session) else { return nil }
        return session
    }

    private func resolveLockedVariant(deck: Deck, selected: DeckVariant?) async -> DeckVariant? {
        if let selected, selected.deckID == deck.id {
            return selected
        }
        let deckVariants = variants(for: deck.id)
        if let current = deckVariants.first(where: \.isCurrent) ?? deckVariants.first {
            return current
        }
        guard let variantRepository else { return nil }
        let snapshot = DeckVariant(
            deckID: deck.id,
            name: "v1",
            entries: DeckVariant.entries(for: deck),
            isCurrent: true
        )
        do {
            try await variantRepository.save(snapshot)
            variants.append(snapshot)
            return snapshot
        } catch {
            logger?.error("Failed snapshotting variant for league day: \(error)")
            return nil
        }
    }

    /// Adds the next round (pairing first, result later) or a round
    /// with its result in one go. Returns the stored round.
    @discardableResult
    func addRound(
        sessionID: UUID,
        tableNote: String?,
        opponentName: String?,
        opponentArchetype: String,
        outcome: MatchOutcome?,
        wentFirst: Bool?,
        notes: String?
    ) async -> LeagueDayRound? {
        guard var session = session(id: sessionID), session.isActive else { return nil }
        var round = LeagueDayRound(
            number: session.nextRoundNumber,
            tableNote: cleaned(tableNote),
            opponentName: cleaned(opponentName),
            opponentArchetype: opponentArchetype.trimmingCharacters(in: .whitespacesAndNewlines),
            outcome: outcome,
            wentFirst: wentFirst,
            notes: cleaned(notes),
            recordedAt: outcome == nil ? nil : Date()
        )
        session.rounds.append(round)
        session.updatedAt = Date()
        guard await persist(session) else { return nil }
        round = await syncMatchRecord(session: session, round: round)
        return round
    }

    /// The few-tap path between rounds: one tap on W/L/T records (or
    /// corrects) the result and updates the match tracker in step.
    func recordOutcome(sessionID: UUID, roundID: UUID, outcome: MatchOutcome?) async {
        guard var session = session(id: sessionID),
              let index = session.rounds.firstIndex(where: { $0.id == roundID }) else { return }
        session.rounds[index].outcome = outcome
        if outcome != nil, session.rounds[index].recordedAt == nil {
            session.rounds[index].recordedAt = Date()
        }
        if outcome == nil {
            session.rounds[index].recordedAt = nil
        }
        session.updatedAt = Date()
        guard await persist(session) else { return }
        _ = await syncMatchRecord(session: session, round: session.rounds[index])
    }

    func updateRound(sessionID: UUID, round: LeagueDayRound) async {
        guard var session = session(id: sessionID),
              let index = session.rounds.firstIndex(where: { $0.id == round.id }) else { return }
        var edited = round
        edited.tableNote = cleaned(round.tableNote)
        edited.opponentName = cleaned(round.opponentName)
        edited.notes = cleaned(round.notes)
        edited.opponentArchetype = round.opponentArchetype
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if edited.outcome != nil, edited.recordedAt == nil {
            edited.recordedAt = Date()
        }
        session.rounds[index] = edited
        session.updatedAt = Date()
        guard await persist(session) else { return }
        _ = await syncMatchRecord(session: session, round: edited)
    }

    func deleteRound(sessionID: UUID, roundID: UUID) async {
        guard var session = session(id: sessionID),
              let round = session.rounds.first(where: { $0.id == roundID }) else { return }
        session.rounds.removeAll { $0.id == roundID }
        session.updatedAt = Date()
        guard await persist(session) else { return }
        if let matchRecordID = round.matchRecordID, let matchRepository {
            do {
                try await matchRepository.delete(id: matchRecordID)
                matchSyncFailed = false
            } catch {
                logger?.error("Failed deleting match record for round: \(error)")
                matchSyncFailed = true
            }
        }
    }

    /// Ends the day. Placement and Championship Points are optional
    /// and manual: points, when given, land in the season register
    /// linked to this session. Nothing is computed from a points
    /// table the app does not bundle.
    func finishSession(
        sessionID: UUID,
        finalPlacement: Int?,
        championshipSeason: String?,
        championshipPoints points: Int?,
        championshipEventType: ChampionshipEventType
    ) async -> Bool {
        guard var session = session(id: sessionID) else { return false }
        session.status = .completed
        session.endedAt = Date()
        session.finalPlacement = finalPlacement.flatMap { $0 > 0 ? $0 : nil }
        session.updatedAt = Date()
        guard await persist(session) else { return false }
        if let points, points >= 0,
           let season = cleaned(championshipSeason) {
            let entry = ChampionshipPointsEntry(
                season: season,
                date: session.startedAt,
                eventType: championshipEventType,
                eventName: session.title,
                placement: session.finalPlacement,
                points: points,
                leagueDaySessionID: session.id
            )
            await saveChampionshipPoints(entry)
        }
        return true
    }

    func reopenSession(sessionID: UUID) async {
        guard var session = session(id: sessionID), activeSession == nil else {
            if activeSession != nil {
                errorMessage = L10n.LeagueDay.activeExists
            }
            return
        }
        session.status = .active
        session.endedAt = nil
        session.updatedAt = Date()
        _ = await persist(session)
    }

    func deleteSession(id: UUID) async {
        // Match-tracker records stay: they are real recorded games and
        // per-variant statistics must not lose them with the day log.
        do {
            try await repository.deleteSession(id: id)
            sessions.removeAll { $0.id == id }
            errorMessage = nil
        } catch {
            logger?.error("Failed deleting league day session: \(error)")
            errorMessage = L10n.LeagueDay.saveError
        }
    }

    // MARK: - Championship Points

    @discardableResult
    func saveChampionshipPoints(_ entry: ChampionshipPointsEntry) async -> Bool {
        var entry = entry
        entry.season = entry.season.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.eventName = entry.eventName.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.points = max(0, entry.points)
        guard !entry.season.isEmpty, !entry.eventName.isEmpty else { return false }
        do {
            try await repository.saveChampionshipPoints(entry)
            championshipPoints.removeAll { $0.id == entry.id }
            championshipPoints.append(entry)
            championshipPoints.sort { $0.date > $1.date }
            errorMessage = nil
            return true
        } catch {
            logger?.error("Failed saving championship points: \(error)")
            errorMessage = L10n.LeagueDay.saveError
            return false
        }
    }

    func deleteChampionshipPoints(id: UUID) async {
        do {
            try await repository.deleteChampionshipPoints(id: id)
            championshipPoints.removeAll { $0.id == id }
            errorMessage = nil
        } catch {
            logger?.error("Failed deleting championship points: \(error)")
            errorMessage = L10n.LeagueDay.saveError
        }
    }

    // MARK: - Loans

    @discardableResult
    func saveLoan(_ loan: CardLoan) async -> Bool {
        var loan = loan
        loan.cardName = loan.cardName.trimmingCharacters(in: .whitespacesAndNewlines)
        loan.counterparty = loan.counterparty.trimmingCharacters(in: .whitespacesAndNewlines)
        loan.purpose = cleaned(loan.purpose)
        loan.notes = cleaned(loan.notes)
        guard !loan.cardName.isEmpty, !loan.counterparty.isEmpty,
              !loan.variantID.isEmpty, !loan.deckLimitID.isEmpty else { return false }
        do {
            try await repository.saveLoan(loan)
            loans.removeAll { $0.id == loan.id }
            loans.append(loan)
            errorMessage = nil
            return true
        } catch {
            logger?.error("Failed saving card loan: \(error)")
            errorMessage = L10n.LeagueDay.saveError
            return false
        }
    }

    /// Return-checklist tap: fully returned <-> back to outstanding.
    func toggleLoanReturned(_ loan: CardLoan) async {
        let target = loan.isFullyReturned ? 0 : loan.quantity
        await setLoanReturnedQuantity(loan, quantity: target)
    }

    func setLoanReturnedQuantity(_ loan: CardLoan, quantity: Int) async {
        _ = await saveLoan(loan.settingReturnedQuantity(quantity, now: Date()))
    }

    func deleteLoan(id: UUID) async {
        do {
            try await repository.deleteLoan(id: id)
            loans.removeAll { $0.id == id }
            errorMessage = nil
        } catch {
            logger?.error("Failed deleting card loan: \(error)")
            errorMessage = L10n.LeagueDay.saveError
        }
    }

    // MARK: - Persistence helpers

    private func persist(_ session: LeagueDaySession) async -> Bool {
        do {
            try await repository.saveSession(session)
            sessions.removeAll { $0.id == session.id }
            sessions.append(session)
            sessions.sort { $0.startedAt > $1.startedAt }
            errorMessage = nil
            return true
        } catch {
            logger?.error("Failed saving league day session: \(error)")
            errorMessage = L10n.LeagueDay.saveError
            return false
        }
    }

    /// Keeps the match tracker in step with a round: creates the
    /// record on first result, updates the same record on correction,
    /// removes it when the result is cleared. The locked variant is
    /// what the statistics get, whatever the deck looks like now.
    private func syncMatchRecord(
        session: LeagueDaySession, round: LeagueDayRound
    ) async -> LeagueDayRound {
        guard let matchRepository else {
            matchSyncFailed = round.outcome != nil
            return round
        }
        var round = round
        do {
            if let outcome = round.outcome {
                let archetype = round.opponentArchetype.isEmpty
                    ? (round.opponentName ?? "")
                    : round.opponentArchetype
                let record = MatchRecord(
                    id: round.matchRecordID ?? UUID(),
                    deckID: session.deckID,
                    deckVariantID: session.deckVariantID,
                    opponentArchetype: DeckArchetype(name: archetype),
                    outcome: outcome,
                    event: session.title,
                    format: session.format,
                    playedAt: round.recordedAt ?? Date(),
                    wentFirst: round.wentFirst,
                    notes: matchNotes(session: session, round: round)
                )
                try await matchRepository.save(record)
                if round.matchRecordID != record.id {
                    round.matchRecordID = record.id
                    if var stored = self.session(id: session.id),
                       let index = stored.rounds.firstIndex(where: { $0.id == round.id }) {
                        stored.rounds[index].matchRecordID = record.id
                        stored.updatedAt = Date()
                        _ = await persist(stored)
                    }
                }
            } else if let matchRecordID = round.matchRecordID {
                try await matchRepository.delete(id: matchRecordID)
                round.matchRecordID = nil
                if var stored = self.session(id: session.id),
                   let index = stored.rounds.firstIndex(where: { $0.id == round.id }) {
                    stored.rounds[index].matchRecordID = nil
                    stored.updatedAt = Date()
                    _ = await persist(stored)
                }
            }
            matchSyncFailed = false
        } catch {
            logger?.error("Failed syncing league day round to match tracker: \(error)")
            matchSyncFailed = true
        }
        return round
    }

    private func matchNotes(session: LeagueDaySession, round: LeagueDayRound) -> String? {
        var parts = ["\(L10n.LeagueDay.round(round.number))"]
        if let tableNote = round.tableNote {
            parts.append("\(L10n.LeagueDay.table): \(tableNote)")
        }
        if let opponentName = round.opponentName {
            parts.append(opponentName)
        }
        if let notes = round.notes {
            parts.append(notes)
        }
        return parts.joined(separator: " · ")
    }

    private func cleaned(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
