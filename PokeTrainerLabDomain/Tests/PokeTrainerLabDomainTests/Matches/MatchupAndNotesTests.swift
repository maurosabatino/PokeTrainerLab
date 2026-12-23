import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class MatchupAndNotesTests {
    @Test
    func test_updateMatchup_upsertEntry() async throws {
        let repo = InMemoryMatchupMatrixRepository()
        let deckID = UUID()
        let entry = MatchupEntry(deckID: deckID, opponentArchetype: DeckArchetype(name: "Gardevoir ex"),
                                 assessment: .favored)
        try await UpdateMatchupAssessmentUseCase().execute(entry, repository: repo)
        let snapshot = try await LoadDeckMatchupMatrixUseCase().execute(deckID: deckID, repository: repo)
        #expect((snapshot.entries.count) == 1)
        #expect((snapshot.entries.first?.assessment) == .favored)
    }

    @Test
    func test_matchupMatrix_aggregatesAverageScore() async throws {
        // throws used by XCTUnwrap on averageAssessmentScore
        let repo = InMemoryMatchupMatrixRepository()
        let deckID = UUID()
        let entries = [
            MatchupEntry(deckID: deckID, opponentArchetype: DeckArchetype(name: "A"), assessment: .favored),
            MatchupEntry(deckID: deckID, opponentArchetype: DeckArchetype(name: "B"), assessment: .unfavored),
            MatchupEntry(deckID: deckID, opponentArchetype: DeckArchetype(name: "C"), assessment: .even)
        ]
        for entry in entries { try await repo.save(entry) }
        let matrix = try await LoadDeckMatchupMatrixUseCase().execute(deckID: deckID, repository: repo)
        #expect((matrix.unfavorableCount) == 1)
        #expect((matrix.favorableCount) == 1)
        let average = try #require(matrix.averageAssessmentScore)
        #expect(isApproximatelyEqual(average, (0.75 + 0.25 + 0.5) / 3, accuracy: 0.0001))
    }

    @Test
    func test_deckNote_emptyNoteIsDeletedNotSaved() async throws {
        let repo = InMemoryDeckNoteRepository()
        let deckID = UUID()
        try await UpdateDeckNoteUseCase().execute(
            DeckNote(deckID: deckID, title: "  ", body: "\n"), repository: repo
        )
        let stored = try await repo.note(for: deckID)
        #expect(stored == nil)
    }

    @Test
    func test_deckNote_nonEmptyNoteIsPersisted() async throws {
        let repo = InMemoryDeckNoteRepository()
        let deckID = UUID()
        let note = DeckNote(deckID: deckID, title: "Plan", body: "Turn 1: setup")
        try await UpdateDeckNoteUseCase().execute(note, repository: repo)
        let stored = try await repo.note(for: deckID)
        #expect((stored?.body) == "Turn 1: setup")
    }
}
