import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class LeagueDayTests {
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

    @Test
    func test_summary_countsRecordPointsPendingAndMatchups() {
        let session = makeSession(rounds: [
            LeagueDayRound(number: 1, opponentArchetype: "Gardevoir ex", outcome: .win),
            LeagueDayRound(number: 2, opponentArchetype: "Gardevoir ex", outcome: .loss),
            LeagueDayRound(number: 3, opponentArchetype: "Dragapult ex", outcome: .tie),
            LeagueDayRound(number: 4, opponentArchetype: "Dragapult ex", outcome: .win),
            LeagueDayRound(number: 5, opponentArchetype: "Raging Bolt ex")
        ])
        let summary = SummarizeLeagueDayUseCase().execute(session: session)
        #expect((summary.recordText) == "2-1-1")
        #expect((summary.points) == 7)
        #expect((summary.pendingRounds) == 1)
        #expect((summary.playedRounds) == 4)
        #expect((summary.archetypeRecords.first?.archetype) == "Dragapult ex")
        #expect((summary.archetypeRecords.first?.recordText) == "1-0-1")
        #expect((session.nextRoundNumber) == 6)
    }

    @Test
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
        #expect((totals.map(\.season)) == ["2025-26", "2024-25"])
        #expect((totals.first?.totalPoints) == 95)
        #expect((totals.first?.eventCount) == 2)
        #expect((totals.first?.bestPlacement) == 1)
    }

    @Test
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
        #expect((availability.lentOut(deckLimitID: "deck_pikachu")) == 2)
        #expect((availability.available(deckLimitID: "deck_pikachu", owned: 4)) == 2)
        #expect((availability.available(deckLimitID: "deck_charmander", owned: 0)) == 2)
        // Lending more than owned clamps at zero, never negative.
        #expect((availability.available(deckLimitID: "deck_pikachu", owned: 1)) == 0)
    }

    @Test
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
        #expect((pikaGap?.owned) == 4)
        #expect((pikaGap?.lentOut) == 1)
        #expect((pikaGap?.available) == 3)
        #expect((pikaGap?.missing) == 1)
        // Borrowed copies complete the deck without entering ownership.
        let charGap = analysis.gaps.first { $0.deckLimitID == charmander.identity.deckLimitID }
        #expect((charGap?.owned) == 0)
        #expect((charGap?.borrowedIn) == 2)
        #expect((charGap?.missing) == 0)
        #expect((analysis.totalAvailable) == 5)
        #expect((analysis.missingCount) == 1)

        // Without loans the pre-v1.3 behaviour is unchanged.
        let plain = AnalyzeDeckGapUseCase().execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 4)],
            cardsByVariantID: ["p1": pikachu, "c1": charmander]
        )
        #expect((plain.totalAvailable) == (plain.totalOwned))
        #expect((plain.missingCount) == 1)
    }

    @Test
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
        #expect((list.items.first?.owned) == 4)
        #expect((list.items.first?.available) == 2)
        #expect((list.items.first?.missing) == 2)
    }

    @Test
    func test_loan_partialReturnClampsAndStamps() {
        let loan = CardLoan(
            direction: .lentOut, variantID: "p1", deckLimitID: "deck_pikachu",
            cardName: "Pikachu", quantity: 3, counterparty: "Luca",
            expectedReturnAt: Date(timeIntervalSince1970: 1_000)
        )
        let now = Date(timeIntervalSince1970: 2_000)
        #expect(loan.isOverdue(now: now))
        let partial = loan.settingReturnedQuantity(2, now: now)
        #expect((partial.outstandingQuantity) == 1)
        #expect(partial.isPartiallyReturned)
        #expect((partial.returnedAt) == nil)
        let full = loan.settingReturnedQuantity(99, now: now)
        #expect((full.returnedQuantity) == 3)
        #expect(full.isFullyReturned)
        #expect((full.returnedAt) == now)
        #expect(!(full.isOverdue(now: now)))
        let reopened = full.settingReturnedQuantity(0, now: now)
        #expect((reopened.returnedAt) == nil)
        #expect((reopened.outstandingQuantity) == 3)
    }

    @Test
    func test_retrocompatibleDecoding_partialAndLegacyPayloads() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        // Store written before CP/loans existed.
        let store = try decoder.decode(
            LeagueDayStore.self, from: Data(#"{"sessions":[]}"#.utf8)
        )
        #expect(store.championshipPoints.isEmpty)
        #expect(store.loans.isEmpty)

        // Empty object reads as an empty store, not corruption.
        let empty = try decoder.decode(LeagueDayStore.self, from: Data("{}".utf8))
        #expect(empty.sessions.isEmpty)

        // Pre-v1.3 gap payload: no loan fields.
        let gap = try decoder.decode(
            CardGap.self,
            from: Data(#"{"deckLimitID":"d","name":"X","required":4,"owned":3}"#.utf8)
        )
        #expect((gap.available) == 3)
        #expect((gap.missing) == 1)
        #expect((gap.lentOut) == 0)

        let item = try decoder.decode(
            ShoppingListItem.self,
            from: Data(
                #"{"deckLimitID":"d","name":"X","required":4,"owned":1,"deckNames":["A"]}"#.utf8
            )
        )
        #expect((item.available) == 1)
        #expect((item.missing) == 3)

        // Unknown future enum raw values degrade instead of failing.
        let deckID = UUID()
        let variantID = UUID()
        let json = """
        {"id":"\(UUID().uuidString)","title":"Cup","deckID":"\(deckID.uuidString)",
         "deckVariantID":"\(variantID.uuidString)","status":"paused","format":"future"}
        """
        let session = try decoder.decode(LeagueDaySession.self, from: Data(json.utf8))
        #expect((session.status) == .active)
        #expect((session.format) == .standard)
        #expect(session.rounds.isEmpty)
    }

    @Test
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
        #expect((decoded.deckVariantID) == (session.deckVariantID))
        #expect((decoded.variantContentHash) == "abc123")
        #expect((decoded.rounds.first?.tableNote) == "12")
        #expect((decoded.rounds.first?.outcome) == .win)
    }
}
