import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class FileMatchRepositoryTests {
    @Test
    func testReopeningPreservesMatchEditsAndOneAssessmentPerDeckAndArchetype() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = directory.appendingPathComponent("competition.json")
        defer { try? FileManager.default.removeItem(at: directory) }

        let first = UUID()
        let second = UUID()
        let archetype = DeckArchetype(name: "Gardevoir ex")
        let when = Date(timeIntervalSince1970: 1_700_000_000)
        let original = MatchRecord(deckID: first, opponentArchetype: archetype, outcome: .loss, playedAt: when)
        let edited = MatchRecord(
            id: original.id, deckID: first, opponentArchetype: archetype,
            outcome: .tie, event: "League", format: .expanded, playedAt: when, notes: "Second game"
        )
        let otherMatch = MatchRecord(deckID: second, opponentArchetype: archetype, outcome: .win, playedAt: when)
        let assessment = MatchupEntry(
            id: edited.id, deckID: first, opponentArchetype: archetype, assessment: .unfavored, updatedAt: when
        )
        let otherAssessment = MatchupEntry(deckID: second, opponentArchetype: archetype, assessment: .even, updatedAt: when)

        let repository = FileMatchRepository(fileURL: file)
        try await repository.save(original)
        try await repository.save(otherMatch)
        try await repository.save(edited)
        try await repository.save(assessment)
        try await repository.save(otherAssessment)

        let reopened = FileMatchRepository(fileURL: file)
        let firstMatches = try await reopened.matches(deckID: first)
        #expect(firstMatches == [edited])
        let dateMatches = try await reopened.matches(in: when...when)
        #expect(Set(dateMatches) == [edited, otherMatch])

        try await reopened.delete(id: edited.id)
        let matchingAssessment = try await reopened.entries(deckID: first)
        #expect(matchingAssessment == [assessment])

        let replacement = MatchupEntry(
            deckID: first, opponentArchetype: DeckArchetype(name: " gardevoir EX "),
            assessment: .favored, notes: "Open with a second attacker.", updatedAt: when
        )
        try await reopened.save(replacement)
        let firstEntries = try await reopened.entries(deckID: first)
        let secondEntries = try await reopened.entries(deckID: second)
        #expect(firstEntries == [replacement])
        #expect(secondEntries == [otherAssessment])

        try await reopened.deleteEntry(id: replacement.id)
        let afterDelete = try await reopened.entries(deckID: first)
        #expect(afterDelete.isEmpty)
    }

    @Test
    func testCorruptArchiveIsPreservedWhenSaving() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("matches.json")

        let original = Data("corrupt".utf8)
        try original.write(to: file)
        let repository = FileMatchRepository(fileURL: file)
        do {
            try await repository.save(MatchRecord(
                deckID: UUID(), opponentArchetype: DeckArchetype(name: "Dragapult ex"), outcome: .win
            ))
            Issue.record(Comment(rawValue: "Corrupt archives must surface a save error"))
        } catch JSONArchiveError.unrecoverableArchive(let quarantined) {
            #expect((quarantined.count) == 1)
            let preservedFile = try #require(quarantined.first)
            #expect((try Data(contentsOf: preservedFile)) == original)
            #expect(!(FileManager.default.fileExists(atPath: file.path)))
        }
    }
}
