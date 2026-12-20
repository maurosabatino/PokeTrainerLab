import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

/// Lightweight catalog projection + batch restore/iCloud writes
/// (performance audit 2026-12-19): summaries must match the full
/// cards field-for-field on the projected columns, and batch saves
/// must land in exactly the state sequential saves would leave.
final class BatchAndSummaryRepositoryTests: XCTestCase {
    private let english = CardLanguage.english
    private let italian = CardLanguage(identifier: "it-IT")
    private let when = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeCard(id: String, name: String, language: CardLanguage) -> PokemonCard {
        PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id,
                functionalCardID: "func_\(id)",
                deckLimitID: "decklimit_\(id)",
                localizedNameKey: "loc_\(id)",
                archetypeID: "arch_\(id)"
            ),
            name: name,
            cardType: .pokemon,
            language: language,
            setCode: "sv10",
            setAbbreviation: "DRI",
            regulationMark: "G",
            collectorNumber: CollectorNumber(full: "001/200", numerator: "001", denominator: "200", numeric: 1),
            rarity: CardRarity(designation: "Rare", icon: "star"),
            illustrator: "5ban Graphics",
            foil: CardFoil(type: "holo", mask: "reverse"),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: URL(string: "https://example.com/\(id).webp")),
            pokemonDetails: PokemonDetails(hp: 60, retreatCost: 1),
            rules: [.attack(CardAttack(name: "Tackle", text: "10 damage"))]
        )
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    // MARK: - Card summaries

    func test_cardSummaries_matchFullCardsOnProjectedFields() async throws {
        let database = try AppDatabase.inMemory()
        let repo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let englishCard = makeCard(id: "sv10-001_en-US", name: "Bulbasaur", language: english)
        let italianCard = makeCard(id: "sv10-001_it-IT", name: "Bulbasaur IT", language: italian)
        try await repo.upsert([englishCard, italianCard])

        let summaries = try await repo.cardSummaries()
        XCTAssertEqual(
            summaries.sorted { $0.id < $1.id },
            [englishCard, italianCard].map(CardSummary.init(card:)).sorted { $0.id < $1.id }
        )

        let italianOnly = try await repo.cardSummaries(language: italian)
        XCTAssertEqual(italianOnly.map(\.id), [italianCard.id])

        let italianSet = CardSet(
            id: "sv10_it-IT", code: italianCard.setCode, name: "Test", abbreviation: "TST",
            language: italian, recordsCount: 1, resourcePath: "", hash: "", seriesID: "sv", sortOrder: 0
        )
        let setSummaries = try await repo.cardSummaries(set: italianSet)
        XCTAssertEqual(setSummaries, [CardSummary(card: italianCard)])

        let targeted = try await repo.cardSummaries(
            variantIDs: [italianCard.id, "missing_en-US"]
        )
        XCTAssertEqual(targeted.map(\.id), [italianCard.id])

        let empty = try await repo.cardSummaries(variantIDs: [])
        XCTAssertTrue(empty.isEmpty)

        let languages = try await repo.catalogLanguages()
        XCTAssertEqual(Set(languages), [english, italian])
    }

    func test_targetedCardReadsKeepReprintsAndLanguageBoundaries() async throws {
        let database = try AppDatabase.inMemory()
        let repo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let englishCard = makeCard(id: "sv10-001_en-US", name: "Bulbasaur", language: english)
        let italianCard = makeCard(id: "sv10-001_it-IT", name: "Bulbasaur IT", language: italian)
        let otherCard = makeCard(id: "sv10-002_en-US", name: "Ivysaur", language: english)
        try await repo.upsert([englishCard, italianCard, otherCard])

        let italianResults = try await repo.cards(language: italian)
        XCTAssertEqual(italianResults.map(\.id), [italianCard.id])

        let results = try await repo.cards(
            variantIDs: [englishCard.id],
            deckLimitIDs: [englishCard.identity.deckLimitID, italianCard.identity.deckLimitID],
            functionalCardIDs: [englishCard.identity.functionalCardID]
        )
        XCTAssertEqual(results.map(\.id).sorted(), [englishCard.id, italianCard.id].sorted())
    }

    func test_pricingBatchOnlyReturnsRequestedRowsAcrossChunks() async throws {
        let database = try AppDatabase.inMemory()
        let repo = database.cardPricingRepository
        let priceRows = (0 ... 505).map {
            CardPricing(variantID: "price-\($0)", language: italian, sourceProvider: .tcgDex, entries: [])
        }
        try await repo.save(priceRows)
        let requested = Array(priceRows.dropLast().map(\.variantID))
        let actual = try await repo.pricing(variantIDs: requested + [requested[0], "missing"])
        XCTAssertEqual(actual.count, requested.count)
        XCTAssertEqual(Set(actual.map(\.variantID)), Set(requested))
        let empty = try await repo.pricing(variantIDs: [])
        XCTAssertTrue(empty.isEmpty)
    }

    func test_ownershipSaveAllAndDeleteBatch_roundTrip() async throws {
        let database = try AppDatabase.inMemory()
        let repo = database.cardOwnershipRepository
        try await repo.saveAll([
            CardOwnership(variantID: "a", copiesCount: 1, updatedAt: when),
            CardOwnership(variantID: "b", copiesCount: 2, updatedAt: when),
            // Duplicate in the same batch: last wins, as sequential saves.
            CardOwnership(variantID: "a", copiesCount: 3, updatedAt: when)
        ])
        var stored = try await repo.ownerships()
        XCTAssertEqual(
            Dictionary(uniqueKeysWithValues: stored.map { ($0.variantID, $0.copiesCount) }),
            ["a": 3, "b": 2]
        )

        let targeted = try await repo.ownerships(for: ["b", "missing"])
        XCTAssertEqual(targeted.map(\.variantID), ["b"])
        let empty = try await repo.ownerships(for: [])
        XCTAssertTrue(empty.isEmpty)

        try await repo.deleteOwnerships(for: ["a", "missing"])
        stored = try await repo.ownerships()
        XCTAssertEqual(stored.map(\.variantID), ["b"])
    }

    // MARK: - File deck batch

    func test_deckSaveAll_matchesSequentialSavesAndNotesValidateAtomically() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = FileDeckRepository(fileURL: directory.appendingPathComponent("decks.json"))

        let alpha = Deck(name: "Alpha")
        let beta = Deck(name: "Beta")
        var renamedAlpha = alpha
        renamedAlpha.name = "Zulu"
        try await repository.saveAll([beta, alpha, renamedAlpha])

        // Name-sorted, duplicate ID resolved to the last version.
        let decks = try await repository.decks()
        XCTAssertEqual(decks.map(\.name), ["Beta", "Zulu"])

        let note = DeckNote(deckID: alpha.id, body: "Setup", updatedAt: when)
        let orphan = DeckNote(deckID: UUID(), body: "Orphan", updatedAt: when)
        do {
            try await repository.saveAll([note, orphan])
            XCTFail("A note for a missing deck must fail the batch")
        } catch FileDeckRepositoryError.deckNotFound {
            // Expected: nothing from the batch was applied.
        }
        let appliedNote = try await repository.note(for: alpha.id)
        XCTAssertNil(appliedNote)

        try await repository.saveAll([note])
        let batchNotes = try await repository.notes(for: [beta.id, alpha.id, UUID()])
        XCTAssertEqual(batchNotes, [note])
        let storedNote = try await repository.note(for: alpha.id)
        XCTAssertEqual(storedNote, note)

        try await repository.deleteAll(ids: [alpha.id, UUID()])
        let remaining = try await repository.decks()
        XCTAssertEqual(remaining.map(\.id), [beta.id])
        let deletedNote = try await repository.note(for: alpha.id)
        XCTAssertNil(deletedNote)
    }

    func test_envelopeCache_externalRewriteIsNotServedStale() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("decks.json")
        let first = FileDeckRepository(fileURL: file)
        let second = FileDeckRepository(fileURL: file)

        try await first.save(Deck(name: "From first"))
        let seenBySecond = try await second.decks()
        XCTAssertEqual(seenBySecond.map(\.name), ["From first"])

        // Second instance rewrites the archive (different size):
        // first must not serve its cached envelope.
        try await second.save(Deck(name: "A much longer deck name from second"))
        let seenByFirst = try await first.decks()
        XCTAssertEqual(
            Set(seenByFirst.map(\.name)),
            ["From first", "A much longer deck name from second"]
        )
    }

    // MARK: - File match batch

    func test_matchEntryVariantBatch_matchesSequentialSemantics() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = FileMatchRepository(fileURL: directory.appendingPathComponent("competition.json"))
        let deckID = UUID()
        let archetype = DeckArchetype(name: "Gardevoir ex")

        let match = MatchRecord(deckID: deckID, opponentArchetype: archetype, outcome: .loss, playedAt: when)
        let edited = MatchRecord(
            id: match.id, deckID: deckID, opponentArchetype: archetype, outcome: .win, playedAt: when
        )
        try await repository.saveAll([match, edited])
        let matches = try await repository.matches()
        XCTAssertEqual(matches, [edited])

        // Entry replacement by (deck, archetype) inside one batch:
        // the later entry wins even under a different ID.
        let firstEntry = MatchupEntry(
            deckID: deckID, opponentArchetype: archetype, assessment: .unfavored, updatedAt: when
        )
        let secondEntry = MatchupEntry(
            deckID: deckID, opponentArchetype: DeckArchetype(name: " gardevoir EX "),
            assessment: .favored, updatedAt: when
        )
        try await repository.saveAll([firstEntry, secondEntry])
        let entries = try await repository.entries(deckID: deckID)
        XCTAssertEqual(entries, [secondEntry])

        // Variant current demotion: last current in batch order wins.
        let entriesFixture = [DeckVariantEntry(deckLimitID: "a", quantity: 4)]
        let current = DeckVariant(
            deckID: deckID, name: "Current", createdAt: when, entries: entriesFixture, isCurrent: true
        )
        let challenger = DeckVariant(
            deckID: deckID, name: "Challenger", createdAt: when, entries: entriesFixture, isCurrent: true
        )
        try await repository.saveAll([current, challenger])
        var variants = try await repository.allVariants()
        XCTAssertEqual(variants.first { $0.id == current.id }?.isCurrent, false)
        XCTAssertEqual(variants.first { $0.id == challenger.id }?.isCurrent, true)

        // Superseded current: saving a current variant then a
        // non-current version of the same ID leaves no current,
        // exactly as sequential saves would.
        let superseding = DeckVariant(
            id: challenger.id, deckID: deckID, name: "Challenger",
            createdAt: when, entries: entriesFixture, isCurrent: false
        )
        try await repository.saveAll([challenger, superseding])
        variants = try await repository.allVariants()
        XCTAssertTrue(variants.allSatisfy { !$0.isCurrent })

        try await repository.deleteVariants(ids: [current.id, challenger.id])
        variants = try await repository.allVariants()
        XCTAssertTrue(variants.isEmpty)
    }

    func test_mergeCompetitionBackup_remapsSameListVariantAndReplacesAssessments() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = FileMatchRepository(fileURL: directory.appendingPathComponent("competition.json"))
        let deckID = UUID()
        let archetype = DeckArchetype(name: "Dragapult")
        let entriesFixture = [DeckVariantEntry(deckLimitID: "a", quantity: 4)]

        let storedVariant = DeckVariant(
            deckID: deckID, name: "Stored", createdAt: when, entries: entriesFixture, isCurrent: true
        )
        try await repository.save(storedVariant)
        let storedEntry = MatchupEntry(
            deckID: deckID, opponentArchetype: archetype, assessment: .even, updatedAt: when
        )
        try await repository.save(storedEntry)

        // Same list under a different ID: imported match remaps to
        // the stored variant instead of duplicating it.
        let importedVariant = DeckVariant(
            deckID: deckID, name: "Imported copy", createdAt: when, entries: entriesFixture, isCurrent: false
        )
        let importedMatch = MatchRecord(
            deckID: deckID, deckVariantID: importedVariant.id,
            opponentArchetype: archetype, outcome: .win, playedAt: when
        )
        let importedEntry = MatchupEntry(
            deckID: deckID, opponentArchetype: archetype, assessment: .favored, updatedAt: when
        )
        try await repository.mergeCompetitionBackup(CompetitionBackup(
            matches: [importedMatch], assessments: [importedEntry], variants: [importedVariant]
        ))

        let variants = try await repository.allVariants()
        XCTAssertEqual(variants.map(\.id), [storedVariant.id])
        let matches = try await repository.matches()
        XCTAssertEqual(matches.first?.deckVariantID, storedVariant.id)
        let entries = try await repository.entries(deckID: deckID)
        XCTAssertEqual(entries, [importedEntry])
    }
}
