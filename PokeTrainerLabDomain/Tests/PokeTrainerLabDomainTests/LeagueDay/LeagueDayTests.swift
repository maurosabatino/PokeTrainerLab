import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class LeagueDayTests: XCTestCase {
    private func makeSession(rounds: [LeagueDayRound]) -> LeagueDaySession {
        LeagueDaySession(
            title: "League Cup",
            deckID: UUID(),
            deckName: "Charizard",
            deckVariantID: UUID(),
            variantName: "v3",
            variantContentHash: "abc123",
            rounds: rounds
        )
    }

    func test_summary_countsRecordPointsPendingAndMatchups() {
        let session = makeSession(rounds: [
            LeagueDayRound(number: 1, opponentArchetype: "Gardevoir ex", outcome: .win),
            LeagueDayRound(number: 2, opponentArchetype: "Gardevoir ex", outcome: .loss),
            LeagueDayRound(number: 3, opponentArchetype: "Dragapult ex", outcome: .tie),
            LeagueDayRound(number: 4, opponentArchetype: "Dragapult ex", outcome: .win),
            LeagueDayRound(number: 5, opponentArchetype: "Raging Bolt ex")
        ])
        let summary = SummarizeLeagueDayUseCase().execute(session: session)
        XCTAssertEqual(summary.recordText, "2-1-1")
        XCTAssertEqual(summary.points, 7)
        XCTAssertEqual(summary.pendingRounds, 1)
        XCTAssertEqual(summary.playedRounds, 4)
        XCTAssertEqual(summary.archetypeRecords.first?.archetype, "Dragapult ex")
        XCTAssertEqual(summary.archetypeRecords.first?.recordText, "1-0-1")
        XCTAssertEqual(session.nextRoundNumber, 6)
    }

    func test_championshipTotals_groupBySeasonMostRecentFirst() {
        let entries = [
            ChampionshipPointsEntry(
                season: "2024-25", date: Date(timeIntervalSince1970: 1_000),
                eventName: "Cup A", placement: 4, points: 50
            ),
            ChampionshipPointsEntry(
                season: "2025-26", date: Date(timeIntervalSince1970: 3_000),
                eventName: "Cup B", placement: 2, points: 80
            ),
            ChampionshipPointsEntry(
                season: "2025-26", date: Date(timeIntervalSince1970: 2_000),
                eventName: "Challenge", placement: 1, points: 15
            )
        ]
        let totals = ChampionshipPointsTotalsUseCase().execute(entries: entries)
        XCTAssertEqual(totals.map(\.season), ["2025-26", "2024-25"])
        XCTAssertEqual(totals.first?.totalPoints, 95)
        XCTAssertEqual(totals.first?.eventCount, 2)
        XCTAssertEqual(totals.first?.bestPlacement, 1)
    }

    func test_loanAvailability_lentOutUnavailableBorrowedCompletes() {
        let loans = [
            CardLoan(
                direction: .lentOut, variantID: "p1", deckLimitID: "deck_pikachu",
                cardName: "Pikachu", quantity: 3, returnedQuantity: 1,
                counterparty: "Luca"
            ),
            CardLoan(
                direction: .borrowedIn, variantID: "c1", deckLimitID: "deck_charmander",
                cardName: "Charmander", quantity: 2, counterparty: "Anna"
            ),
            // Fully returned loans no longer affect availability.
            CardLoan(
                direction: .lentOut, variantID: "p1", deckLimitID: "deck_pikachu",
                cardName: "Pikachu", quantity: 1, returnedQuantity: 1,
                counterparty: "Luca"
            )
        ]
        let availability = LoanAvailability(loans: loans)
        XCTAssertEqual(availability.lentOut(deckLimitID: "deck_pikachu"), 2)
        XCTAssertEqual(availability.available(deckLimitID: "deck_pikachu", owned: 4), 2)
        XCTAssertEqual(availability.available(deckLimitID: "deck_charmander", owned: 0), 2)
        // Lending more than owned clamps at zero, never negative.
        XCTAssertEqual(availability.available(deckLimitID: "deck_pikachu", owned: 1), 0)
    }

    func test_gapAnalysis_isLoanAware() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let charmander = TestCardFactory.make(.init(id: "c1", name: "Charmander"))
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "p1", functionalCardID: "fn",
                     deckLimitID: pikachu.identity.deckLimitID, section: .pokemon, quantity: 4),
            DeckCard(variantID: "c1", functionalCardID: "fn",
                     deckLimitID: charmander.identity.deckLimitID, section: .pokemon, quantity: 2)
        ])
        let loans = [
            CardLoan(
                direction: .lentOut, variantID: "p1",
                deckLimitID: pikachu.identity.deckLimitID,
                cardName: "Pikachu", quantity: 1, counterparty: "Luca"
            ),
            CardLoan(
                direction: .borrowedIn, variantID: "c1",
                deckLimitID: charmander.identity.deckLimitID,
                cardName: "Charmander", quantity: 2, counterparty: "Anna"
            )
        ]
        let analysis = AnalyzeDeckGapUseCase().execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 4)],
            cardsByVariantID: ["p1": pikachu, "c1": charmander],
            loans: loans
        )
        let pikaGap = analysis.gaps.first { $0.deckLimitID == pikachu.identity.deckLimitID }
        XCTAssertEqual(pikaGap?.owned, 4)
        XCTAssertEqual(pikaGap?.lentOut, 1)
        XCTAssertEqual(pikaGap?.available, 3)
        XCTAssertEqual(pikaGap?.missing, 1)
        // Borrowed copies complete the deck without entering ownership.
        let charGap = analysis.gaps.first { $0.deckLimitID == charmander.identity.deckLimitID }
        XCTAssertEqual(charGap?.owned, 0)
        XCTAssertEqual(charGap?.borrowedIn, 2)
        XCTAssertEqual(charGap?.missing, 0)
        XCTAssertEqual(analysis.totalAvailable, 5)
        XCTAssertEqual(analysis.missingCount, 1)

        // Without loans the pre-v1.3 behaviour is unchanged.
        let plain = AnalyzeDeckGapUseCase().execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 4)],
            cardsByVariantID: ["p1": pikachu, "c1": charmander]
        )
        XCTAssertEqual(plain.totalAvailable, plain.totalOwned)
        XCTAssertEqual(plain.missingCount, 1)
    }

    func test_shoppingList_shopsForLentOutNotBorrowed() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "p1", functionalCardID: "fn",
                     deckLimitID: pikachu.identity.deckLimitID, section: .pokemon, quantity: 4)
        ])
        let lent = CardLoan(
            direction: .lentOut, variantID: "p1",
            deckLimitID: pikachu.identity.deckLimitID,
            cardName: "Pikachu", quantity: 2, counterparty: "Luca"
        )
        let list = BuildShoppingListUseCase().execute(
            decks: [deck],
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 4)],
            cardsByVariantID: ["p1": pikachu],
            loans: [lent]
        )
        XCTAssertEqual(list.items.first?.owned, 4)
        XCTAssertEqual(list.items.first?.available, 2)
        XCTAssertEqual(list.items.first?.missing, 2)
    }

    func test_loan_partialReturnClampsAndStamps() {
        let loan = CardLoan(
            direction: .lentOut, variantID: "p1", deckLimitID: "deck_pikachu",
            cardName: "Pikachu", quantity: 3, counterparty: "Luca",
            expectedReturnAt: Date(timeIntervalSince1970: 1_000)
        )
        let now = Date(timeIntervalSince1970: 2_000)
        XCTAssertTrue(loan.isOverdue(now: now))
        let partial = loan.settingReturnedQuantity(2, now: now)
        XCTAssertEqual(partial.outstandingQuantity, 1)
        XCTAssertTrue(partial.isPartiallyReturned)
        XCTAssertNil(partial.returnedAt)
        let full = loan.settingReturnedQuantity(99, now: now)
        XCTAssertEqual(full.returnedQuantity, 3)
        XCTAssertTrue(full.isFullyReturned)
        XCTAssertEqual(full.returnedAt, now)
        XCTAssertFalse(full.isOverdue(now: now))
        let reopened = full.settingReturnedQuantity(0, now: now)
        XCTAssertNil(reopened.returnedAt)
        XCTAssertEqual(reopened.outstandingQuantity, 3)
    }

    func test_retrocompatibleDecoding_partialAndLegacyPayloads() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        // Store written before CP/loans existed.
        let store = try decoder.decode(
            LeagueDayStore.self, from: Data(#"{"sessions":[]}"#.utf8)
        )
        XCTAssertTrue(store.championshipPoints.isEmpty)
        XCTAssertTrue(store.loans.isEmpty)

        // Empty object reads as an empty store, not corruption.
        let empty = try decoder.decode(LeagueDayStore.self, from: Data("{}".utf8))
        XCTAssertTrue(empty.sessions.isEmpty)

        // Pre-v1.3 gap payload: no loan fields.
        let gap = try decoder.decode(
            CardGap.self,
            from: Data(#"{"deckLimitID":"d","name":"X","required":4,"owned":3}"#.utf8)
        )
        XCTAssertEqual(gap.available, 3)
        XCTAssertEqual(gap.missing, 1)
        XCTAssertEqual(gap.lentOut, 0)

        let item = try decoder.decode(
            ShoppingListItem.self,
            from: Data(
                #"{"deckLimitID":"d","name":"X","required":4,"owned":1,"deckNames":["A"]}"#.utf8
            )
        )
        XCTAssertEqual(item.available, 1)
        XCTAssertEqual(item.missing, 3)

        // Unknown future enum raw values degrade instead of failing.
        let deckID = UUID()
        let variantID = UUID()
        let json = """
        {"id":"\(UUID().uuidString)","title":"Cup","deckID":"\(deckID.uuidString)",
         "deckVariantID":"\(variantID.uuidString)","status":"paused","format":"future"}
        """
        let session = try decoder.decode(LeagueDaySession.self, from: Data(json.utf8))
        XCTAssertEqual(session.status, .active)
        XCTAssertEqual(session.format, .standard)
        XCTAssertTrue(session.rounds.isEmpty)
    }

    func test_sessionRoundTrip_preservesLockedVariantAndRounds() throws {
        let session = makeSession(rounds: [
            LeagueDayRound(
                number: 1, tableNote: "12", opponentName: "Luca",
                opponentArchetype: "Gardevoir ex", outcome: .win, wentFirst: true
            )
        ])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(
            LeagueDaySession.self, from: encoder.encode(session)
        )
        XCTAssertEqual(decoded.deckVariantID, session.deckVariantID)
        XCTAssertEqual(decoded.variantContentHash, "abc123")
        XCTAssertEqual(decoded.rounds.first?.tableNote, "12")
        XCTAssertEqual(decoded.rounds.first?.outcome, .win)
    }
}
