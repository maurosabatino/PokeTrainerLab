import Foundation
import Testing
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

@Suite(.serialized)
final class FileMatchRepositoryVariantTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
    private let deckID = UUID()

    private var fileURL: URL {
        directory.appendingPathComponent("competition.json")
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func variant(name: String, bossCopies: Int, isCurrent: Bool = true) -> DeckVariant {
        DeckVariant(
            deckID: deckID,
            name: name,
            entries: [DeckVariantEntry(deckLimitID: "boss", quantity: bossCopies)],
            isCurrent: isCurrent
        )
    }

    @Test
    func test_saveVariant_keepsSingleCurrentPerDeck() async throws {
        let repository = FileMatchRepository(fileURL: fileURL)
        let first = variant(name: "v1", bossCopies: 2)
        let second = variant(name: "v2", bossCopies: 3)

        try await repository.save(first)
        try await repository.save(second)

        let stored = try await repository.variants(deckID: deckID)
        #expect((stored.count) == 2)
        #expect((stored.filter(\.isCurrent).map(\.id)) == [second.id])
    }

    @Test
    func test_deleteVariant_detachesMatchesButKeepsThem() async throws {
        let repository = FileMatchRepository(fileURL: fileURL)
        let stored = variant(name: "v1", bossCopies: 2)
        try await repository.save(stored)
        let record = MatchRecord(
            deckID: deckID,
            deckVariantID: stored.id,
            opponentArchetype: DeckArchetype(name: "Gardevoir ex"),
            outcome: .win,
            wentFirst: true
        )
        try await repository.save(record)

        try await repository.deleteVariant(id: stored.id)

        let variants = try await repository.variants(deckID: deckID)
        let matches = try await repository.matches(deckID: deckID)
        #expect(variants.isEmpty)
        #expect((matches.count) == 1)
        #expect((matches.first?.deckVariantID) == nil)
        #expect((matches.first?.wentFirst) == true)
    }

    @Test
    func test_legacyArchiveWithoutVariantsDecodes() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let legacy = """
        {"version":1,"assessments":[],"matches":[
          {"id":"\(UUID().uuidString)","deckID":"\(deckID.uuidString)",
           "opponentArchetype":{"name":"Gardevoir ex"},"outcome":"loss",
           "format":"standard","playedAt":1700000000}
        ]}
        """
        try Data(legacy.utf8).write(to: fileURL)
        let repository = FileMatchRepository(fileURL: fileURL)

        let matches = try await repository.matches(deckID: deckID)
        let variants = try await repository.variants(deckID: deckID)
        #expect((matches.count) == 1)
        #expect((matches.first?.deckVariantID) == nil)
        #expect(variants.isEmpty)
    }

    @Test
    func test_backupRoundTrip_includesVariants() async throws {
        let repository = FileMatchRepository(fileURL: fileURL)
        let stored = variant(name: "v1", bossCopies: 2)
        try await repository.save(stored)
        try await repository.save(MatchRecord(
            deckID: deckID,
            deckVariantID: stored.id,
            opponentArchetype: DeckArchetype(name: "Gardevoir ex"),
            outcome: .win
        ))

        let backup = try await repository.competitionBackup()
        #expect((backup.variants) == [stored])

        let restored = FileMatchRepository(
            fileURL: directory.appendingPathComponent("restored.json")
        )
        try await restored.mergeCompetitionBackup(backup)
        let restoredVariants = try await restored.variants(deckID: deckID)
        let restoredMatches = try await restored.matches(deckID: deckID)
        #expect(restoredVariants == [stored])
        #expect((restoredMatches.first?.deckVariantID) == (stored.id))
    }

    @Test
    func test_mergeBackup_remapsSameListVariantToStoredOne() async throws {
        let repository = FileMatchRepository(fileURL: fileURL)
        let stored = variant(name: "v1", bossCopies: 2)
        try await repository.save(stored)

        let importedTwin = variant(name: "v1 importata", bossCopies: 2)
        let importedMatch = MatchRecord(
            deckID: deckID,
            deckVariantID: importedTwin.id,
            opponentArchetype: DeckArchetype(name: "Gardevoir ex"),
            outcome: .win
        )
        try await repository.mergeCompetitionBackup(CompetitionBackup(
            matches: [importedMatch],
            assessments: [],
            variants: [importedTwin]
        ))

        let variants = try await repository.variants(deckID: deckID)
        let matches = try await repository.matches(deckID: deckID)
        #expect((variants.map(\.id)) == [stored.id])
        #expect((matches.first?.deckVariantID) == (stored.id))
    }
}
