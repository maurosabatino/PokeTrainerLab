import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class LeagueDayViewModelTests: XCTestCase {
    private func makeDeck() -> Deck {
        Deck(name: "Charizard", cards: [
            DeckCard(
                variantID: "p1", functionalCardID: "fn", deckLimitID: "deck_pikachu",
                section: .pokemon, quantity: 4
            )
        ])
    }

    private func makeModel(
        deck: Deck,
        variants: [DeckVariant] = []
    ) -> (LeagueDayViewModel, LeagueDayFakeStore, LeagueDayFakeCompetition) {
        let store = LeagueDayFakeStore()
        let competition = LeagueDayFakeCompetition(variants: variants)
        let model = LeagueDayViewModel(
            repository: store,
            deckRepository: LeagueDayFakeDecks(decks: [deck]),
            variantRepository: competition,
            matchRepository: competition,
            personalEventRepository: LeagueDayFakeEvents()
        )
        return (model, store, competition)
    }

    func testTournamentDay_locksVariantSyncsMatchesAndFinishesWithCP() async throws {
        let deck = makeDeck()
        let variant = DeckVariant(
            deckID: deck.id, name: "v2",
            entries: DeckVariant.entries(for: deck), isCurrent: true
        )
        let (model, store, competition) = makeModel(deck: deck, variants: [variant])
        await model.load()

        let session = await model.startSession(
            title: "League Cup", deck: deck, variant: nil, event: nil, format: .standard
        )
        XCTAssertEqual(session?.deckVariantID, variant.id)
        XCTAssertEqual(session?.variantName, "v2")
        XCTAssertEqual(session?.variantContentHash, variant.contentHash)

        // One active day at a time.
        let second = await model.startSession(
            title: "Other", deck: deck, variant: nil, event: nil, format: .standard
        )
        XCTAssertNil(second)
        XCTAssertNotNil(model.errorMessage)

        guard let session else { return XCTFail("session expected") }
        let round = await model.addRound(
            sessionID: session.id, tableNote: "12", opponentName: "Luca",
            opponentArchetype: "Gardevoir ex", outcome: nil, wentFirst: true, notes: nil
        )
        XCTAssertEqual(round?.number, 1)
        XCTAssertTrue(competition.matches.isEmpty)

        // Few-tap result: lands in the match tracker on the locked variant.
        await model.recordOutcome(sessionID: session.id, roundID: try XCTUnwrap(round).id, outcome: .win)
        XCTAssertEqual(competition.matches.count, 1)
        XCTAssertEqual(competition.matches.first?.deckVariantID, variant.id)
        XCTAssertEqual(competition.matches.first?.outcome, .win)
        XCTAssertEqual(competition.matches.first?.event, "League Cup")

        // Correction updates the same record, never duplicates it.
        await model.recordOutcome(sessionID: session.id, roundID: try XCTUnwrap(round).id, outcome: .loss)
        XCTAssertEqual(competition.matches.count, 1)
        XCTAssertEqual(competition.matches.first?.outcome, .loss)

        let round2 = await model.addRound(
            sessionID: session.id, tableNote: nil, opponentName: nil,
            opponentArchetype: "Dragapult ex", outcome: .tie, wentFirst: nil, notes: nil
        )
        XCTAssertEqual(round2?.number, 2)
        XCTAssertEqual(competition.matches.count, 2)
        XCTAssertEqual(model.summary(for: try XCTUnwrap(model.session(id: session.id))).recordText, "0-1-1")

        // Clearing a result removes its tracker record.
        await model.recordOutcome(sessionID: session.id, roundID: try XCTUnwrap(round2).id, outcome: nil)
        XCTAssertEqual(competition.matches.count, 1)

        let finished = await model.finishSession(
            sessionID: session.id, finalPlacement: 4,
            championshipSeason: "2025-26", championshipPoints: 50,
            championshipEventType: .leagueCup
        )
        XCTAssertTrue(finished)
        XCTAssertNil(model.activeSession)
        XCTAssertEqual(model.pastSessions.first?.finalPlacement, 4)
        XCTAssertEqual(model.championshipPoints.first?.points, 50)
        XCTAssertEqual(model.championshipPoints.first?.leagueDaySessionID, session.id)
        XCTAssertEqual(model.seasonTotals.first?.totalPoints, 50)
        XCTAssertEqual(store.stored.sessions.count, 1)
        XCTAssertEqual(store.stored.championshipPoints.count, 1)
    }

    func testStartWithoutVariant_snapshotsCurrentListAsV1() async {
        let deck = makeDeck()
        let (model, _, competition) = makeModel(deck: deck)
        await model.load()
        let session = await model.startSession(
            title: "League night", deck: deck, variant: nil, event: nil, format: .standard
        )
        XCTAssertEqual(session?.variantName, "v1")
        XCTAssertEqual(competition.variants.count, 1)
        XCTAssertEqual(session?.deckVariantID, competition.variants.first?.id)
    }

    func testLoansChecklistAndChampionshipValidation() async throws {
        let deck = makeDeck()
        let (model, _, _) = makeModel(deck: deck)
        await model.load()

        let loan = CardLoan(
            direction: .lentOut, variantID: "p1", deckLimitID: "deck_pikachu",
            cardName: "Pikachu", quantity: 3, counterparty: "Luca",
            expectedReturnAt: Date().addingTimeInterval(-3600)
        )
        let saved = await model.saveLoan(loan)
        XCTAssertTrue(saved)
        XCTAssertEqual(model.outstandingLoans.count, 1)
        XCTAssertTrue(model.outstandingLoans.first?.isOverdue(now: Date()) ?? false)

        await model.setLoanReturnedQuantity(loan, quantity: 2)
        XCTAssertEqual(model.outstandingLoans.first?.outstandingQuantity, 1)

        await model.toggleLoanReturned(try XCTUnwrap(model.outstandingLoans.first))
        XCTAssertTrue(model.outstandingLoans.isEmpty)
        XCTAssertEqual(model.returnedLoans.count, 1)

        await model.toggleLoanReturned(try XCTUnwrap(model.returnedLoans.first))
        XCTAssertEqual(model.outstandingLoans.first?.outstandingQuantity, 3)

        // Blank season/event CP entries are refused, not stored.
        let invalid = await model.saveChampionshipPoints(ChampionshipPointsEntry(
            season: "  ", eventName: "Cup", points: 10
        ))
        XCTAssertFalse(invalid)
        XCTAssertTrue(model.championshipPoints.isEmpty)

        let valid = await model.saveChampionshipPoints(ChampionshipPointsEntry(
            season: "2025-26", eventType: .regional, eventName: "Regional",
            placement: 16, points: 120
        ))
        XCTAssertTrue(valid)
        XCTAssertEqual(model.lastSeason, "2025-26")
        await model.deleteChampionshipPoints(id: try XCTUnwrap(model.championshipPoints.first).id)
        XCTAssertTrue(model.championshipPoints.isEmpty)
    }
}

final class LeagueDayRepositoryTests: XCTestCase {
    private func makeDefaults() throws -> (UserDefaults, String) {
        let suite = "league-day-tests-\(UUID().uuidString)"
        return (try XCTUnwrap(UserDefaults(suiteName: suite)), suite)
    }

    func testRoundTripAndLegacyBareStorePayload() async throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = UserDefaultsLeagueDayRepository(userDefaults: defaults)

        // Legacy payload: bare store, collections added later missing.
        defaults.set(
            Data(#"{"sessions":[]}"#.utf8),
            forKey: "pokeTrainerLab.leagueDay.v1"
        )
        let legacy = try await repository.store()
        XCTAssertTrue(legacy.sessions.isEmpty)
        XCTAssertTrue(legacy.loans.isEmpty)

        let loan = CardLoan(
            direction: .borrowedIn, variantID: "p1", deckLimitID: "deck_pikachu",
            cardName: "Pikachu", quantity: 2, counterparty: "Anna"
        )
        try await repository.saveLoan(loan)
        try await repository.saveChampionshipPoints(ChampionshipPointsEntry(
            season: "2025-26", eventName: "Cup", points: 50
        ))
        let stored = try await repository.store()
        XCTAssertEqual(stored.loans.first?.cardName, "Pikachu")
        XCTAssertEqual(stored.championshipPoints.first?.points, 50)
        let outstanding = try await repository.outstandingLoans()
        XCTAssertEqual(outstanding.count, 1)

        try await repository.deleteLoan(id: loan.id)
        let afterDelete = try await repository.store()
        XCTAssertTrue(afterDelete.loans.isEmpty)
        XCTAssertEqual(afterDelete.championshipPoints.count, 1)
    }

    func testCorruptedStoreThrowsAndIsNotOverwritten() async throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let corrupted = Data("not json".utf8)
        defaults.set(corrupted, forKey: "pokeTrainerLab.leagueDay.v1")
        let repository = UserDefaultsLeagueDayRepository(userDefaults: defaults)

        do {
            _ = try await repository.store()
            XCTFail("expected corrupted store error")
        } catch {
            XCTAssertEqual(error as? LeagueDayRepositoryError, .corruptedStore)
        }
        do {
            try await repository.saveLoan(CardLoan(
                direction: .lentOut, variantID: "p1", deckLimitID: "d",
                cardName: "Pikachu", quantity: 1, counterparty: "Luca"
            ))
            XCTFail("expected corrupted store error")
        } catch {
            XCTAssertEqual(error as? LeagueDayRepositoryError, .corruptedStore)
        }
        XCTAssertEqual(defaults.data(forKey: "pokeTrainerLab.leagueDay.v1"), corrupted)
    }
}

// MARK: - Fakes

private final class LeagueDayFakeStore: LeagueDayRepository, @unchecked Sendable {
    private(set) var stored = LeagueDayStore()

    func store() async throws -> LeagueDayStore { stored }

    func saveSession(_ session: LeagueDaySession) async throws {
        stored.sessions.removeAll { $0.id == session.id }
        stored.sessions.append(session)
    }

    func deleteSession(id: LeagueDaySession.ID) async throws {
        stored.sessions.removeAll { $0.id == id }
    }

    func saveChampionshipPoints(_ entry: ChampionshipPointsEntry) async throws {
        stored.championshipPoints.removeAll { $0.id == entry.id }
        stored.championshipPoints.append(entry)
    }

    func deleteChampionshipPoints(id: ChampionshipPointsEntry.ID) async throws {
        stored.championshipPoints.removeAll { $0.id == id }
    }

    func saveLoan(_ loan: CardLoan) async throws {
        stored.loans.removeAll { $0.id == loan.id }
        stored.loans.append(loan)
    }

    func deleteLoan(id: CardLoan.ID) async throws {
        stored.loans.removeAll { $0.id == id }
    }
}

private struct LeagueDayFakeDecks: DeckRepository {
    let decks: [Deck]

    func decks() async throws -> [Deck] { decks }
    func deck(id: Deck.ID) async throws -> Deck? { decks.first { $0.id == id } }
    func save(_ deck: Deck) async throws {}
    func delete(id: Deck.ID) async throws {}
}

private struct LeagueDayFakeEvents: PersonalEventRepository {
    func events() async throws -> [PersonalEvent] { [] }
    func save(_ event: PersonalEvent) async throws {}
    func delete(id: PersonalEvent.ID) async throws {}
}

private final class LeagueDayFakeCompetition: MatchRecordRepository,
    DeckVariantRepository, @unchecked Sendable {
    private(set) var matches: [MatchRecord] = []
    private(set) var variants: [DeckVariant]

    init(variants: [DeckVariant]) {
        self.variants = variants
    }

    func matches() async throws -> [MatchRecord] { matches }
    func match(id: MatchRecord.ID) async throws -> MatchRecord? {
        matches.first { $0.id == id }
    }

    func matches(deckID: Deck.ID) async throws -> [MatchRecord] {
        matches.filter { $0.deckID == deckID }
    }

    func matches(in dateRange: ClosedRange<Date>) async throws -> [MatchRecord] {
        matches.filter { dateRange.contains($0.playedAt) }
    }

    func save(_ match: MatchRecord) async throws {
        matches.removeAll { $0.id == match.id }
        matches.append(match)
    }

    func delete(id: MatchRecord.ID) async throws {
        matches.removeAll { $0.id == id }
    }

    func variants(deckID: Deck.ID) async throws -> [DeckVariant] {
        variants.filter { $0.deckID == deckID }
    }

    func allVariants() async throws -> [DeckVariant] { variants }

    func save(_ variant: DeckVariant) async throws {
        variants.removeAll { $0.id == variant.id }
        variants.append(variant)
    }

    func deleteVariant(id: DeckVariant.ID) async throws {
        variants.removeAll { $0.id == id }
    }
}
