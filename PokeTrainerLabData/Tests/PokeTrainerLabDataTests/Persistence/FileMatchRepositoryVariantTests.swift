import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class FileMatchRepositoryVariantTests: XCTestCase {
    private var directory: URL!
    private var fileURL: URL!
    private let deckID = UUID()

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        fileURL = directory.appendingPathComponent("competition.json")
    }

    override func tearDownWithError() throws {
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

    func test_saveVariant_keepsSingleCurrentPerDeck() async throws {
        let repository = FileMatchRepository(fileURL: fileURL)
        let first = variant(name: "v1", bossCopies: 2)
        let second = variant(name: "v2", bossCopies: 3)

        try await repository.save(first)
        try await repository.save(second)

        let stored = try await repository.variants(deckID: deckID)
        XCTAssertEqual(stored.count, 2)
        XCTAssertEqual(stored.filter(\.isCurrent).map(\.id), [second.id])
    }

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
        XCTAssertTrue(variants.isEmpty)
        XCTAssertEqual(matches.count, 1)
        XCTAssertNil(matches.first?.deckVariantID)
        XCTAssertEqual(matches.first?.wentFirst, true)
    }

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
        XCTAssertEqual(matches.count, 1)
        XCTAssertNil(matches.first?.deckVariantID)
        XCTAssertTrue(variants.isEmpty)
    }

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
        XCTAssertEqual(backup.variants, [stored])

        let restored = FileMatchRepository(
            fileURL: directory.appendingPathComponent("restored.json")
        )
        try await restored.mergeCompetitionBackup(backup)
        let restoredVariants = try await restored.variants(deckID: deckID)
        let restoredMatches = try await restored.matches(deckID: deckID)
        XCTAssertEqual(restoredVariants, [stored])
        XCTAssertEqual(restoredMatches.first?.deckVariantID, stored.id)
    }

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
        XCTAssertEqual(variants.map(\.id), [stored.id])
        XCTAssertEqual(matches.first?.deckVariantID, stored.id)
    }
}
