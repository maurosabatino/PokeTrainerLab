import Foundation
import GRDB
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

struct UserDataReadOnlyBootstrapTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private struct Reader: UserDataSyncReadProvider {
        let records: [SyncRecordEnvelope]
        var status: UserDataSyncAvailability = .available
        func availability() async -> UserDataSyncAvailability { status }
        func pull(since: Date?) async throws -> [SyncRecordEnvelope] { records }
    }

    private func ownership(_ id: String, _ copies: Int) throws -> SyncRecordEnvelope {
        try SyncEnvelopeMapper.envelope(ownership: CardOwnership(variantID: id, copiesCount: copies), updatedAt: now)
    }

    @Test func previewDistinguishesMatchingConflictingMissingAndUnknown() async throws {
        let matching = Deck(name: "Same")
        let old = Deck(name: "Old")
        let changed = Deck(id: old.id, name: "Remote")
        let missing = Deck(name: "New")
        let localOnly = Deck(name: "Local")
        let remote = try [
            SyncEnvelopeMapper.envelope(deck: matching, updatedAt: now),
            SyncEnvelopeMapper.envelope(deck: changed, updatedAt: now),
            SyncEnvelopeMapper.envelope(deck: missing, updatedAt: now),
            ownership("known", 2), ownership("different", 7), ownership("missing", 3), ownership("unknown", 4),
            SyncRecordEnvelope(kind: .ownership, recordID: "deleted", updatedAt: now, deletedAt: now, payload: Data())
        ]
        let reader = UserDataReadOnlyBootstrap(provider: Reader(records: remote))
        let plan = try await reader.preview(localDecks: [matching, old, localOnly],
             localOwnership: [.init(variantID: "known", copiesCount: 2), .init(variantID: "different", copiesCount: 1)],
             catalogVariantIDs: ["known", "different", "missing"])
        #expect(plan.report.remoteDecks == 3)
        #expect(plan.report.remoteOwnershipVariants == 4)
        #expect(plan.report.remoteCopies == 16)
        #expect(plan.report.matchingDecks == 1)
        #expect(plan.report.matchingOwnership == 1)
        #expect(plan.report.mismatchedDecks == 1)
        #expect(plan.report.mismatchedOwnership == 1)
        #expect(plan.report.localOnlyDecks == 1)
        #expect(plan.report.tombstones == 1)
        #expect(plan.report.unknownCatalogVariants == 1)
        #expect(plan.missingDecks == [missing])
        #expect(plan.missingOwnership.map(\.id) == ["missing"])
    }

    @Test func invalidAndConflictingDuplicatesAreNeverImportable() throws {
        let a = try ownership("conflict", 2)
        let b = try ownership("conflict", 4)
        let malformed = SyncRecordEnvelope(kind: .ownership, recordID: "invalid", updatedAt: now, payload: Data("no".utf8))
        let valid = try ownership("valid", 3)
        let plan = try UserDataReadOnlyBootstrap.plan(remote: [a, b, malformed, valid, valid], localDecks: [],
            localOwnership: [], catalogVariantIDs: ["conflict", "invalid", "valid"], now: now)
        #expect(plan.report.invalidRecords == 2)
        #expect(plan.report.importableOwnership == 1)
        #expect(plan.missingOwnership.map(\.id) == ["valid"])
    }

    @Test func unavailableCloudIsNotAnEmptySnapshot() async {
        let service = UserDataReadOnlyBootstrap(provider: Reader(records: [], status: .unavailable(reason: .noAccount)))
        await #expect(throws: UserDataBootstrapError.self) {
            _ = try await service.preview(localDecks: [], localOwnership: [], catalogVariantIDs: [])
        }
    }

    @Test func reconstructsMissingDexPrintingAndImportsOnlyExactIdentity() async throws {
        let db = try AppDatabase.inMemory()
        let baseID = "fixture_it-IT"
        let base = PokemonCard(id: baseID,
            identity: CardIdentity(variantID: baseID, functionalCardID: "functional", deckLimitID: "limit", localizedNameKey: "fixture"),
            name: "Fixture", cardType: .pokemon, language: .italian, setCode: "sv01",
            collectorNumber: CollectorNumber(full: "1", numerator: "1", denominator: "100", numeric: 1),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil))
        try await db.dbWriter.write { writer in try RecordMappers.record(from: base).insert(writer) }
        let id = DexDerivedPrinting.identifier(baseID: baseID, finish: "Poké Ball Holo")
        let unresolvable = DexDerivedPrinting.identifier(baseID: "unavailable_it-IT", finish: "Holo")
        let reader = UserDataReadOnlyBootstrap(provider: Reader(records: try [ownership(id, 4), ownership(unresolvable, 1)]))
        let plan = try await reader.preview(localDecks: [], localOwnership: [], catalogVariantIDs: [baseID], catalogRepository: db.cardRepository)
        #expect(plan.report.reconstructedVariants == 1)
        #expect(plan.report.unknownCatalogVariants == 1)
        #expect(plan.report.importableCopies == 4)
        #expect(try await db.cardOwnershipRepository.ownership(for: id) == nil)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = FileDeckRepository(fileURL: root.appendingPathComponent("decks.json"))
        let result = try await UserDataReadOnlyBootstrap.importMissing(plan, deckRepository: repo, database: db)
        #expect(result.insertedDerivedPrintings == 1)
        #expect(result.insertedOwnership == 1)
        #expect(try await db.cardRepository.card(id: id, language: .italian).identity.functionalCardID == "functional")
        #expect(try await db.cardOwnershipRepository.ownership(for: id)?.copiesCount == 4)
        #expect(try await db.cardOwnershipRepository.ownership(for: unresolvable) == nil)
    }

    @Test func ordinaryOwnershipRestoreHydratesExactDerivedPrinting() async throws {
        let db = try AppDatabase.inMemory()
        let baseID = "restored_it-IT"
        let base = PokemonCard(id: baseID, identity: CardIdentity(variantID: baseID, functionalCardID: "functional", deckLimitID: "limit", localizedNameKey: "fixture"),
            name: "Fixture", cardType: .pokemon, language: .italian, setCode: "sv01",
            collectorNumber: CollectorNumber(full: "1", numerator: "1", denominator: "100", numeric: 1),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil))
        try await db.dbWriter.write { writer in try RecordMappers.record(from: base).insert(writer) }
        let id = DexDerivedPrinting.identifier(baseID: baseID, finish: "Expansion Stamp")
        try await db.cardOwnershipRepository.saveAll([.init(variantID: id, copiesCount: 2)])
        #expect(try await db.cardRepository.card(id: id, language: .italian).identity.functionalCardID == "functional")
        #expect(try await db.cardOwnershipRepository.ownership(for: id)?.copiesCount == 2)
    }

    @Test func localImportIsAdditiveIdempotentAndPreservesConcurrentEdits() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = FileDeckRepository(fileURL: root.appendingPathComponent("Decks/decks.json"))
        let db = try AppDatabase.inMemory()
        let visible = ["accepted", "changed"]
        try await db.dbWriter.write { writer in
            for id in visible {
                let card = PokemonCard(id: id, identity: CardIdentity(variantID: id, functionalCardID: id, deckLimitID: id, localizedNameKey: id),
                    name: id, cardType: .pokemon, language: .italian, setCode: "sv01",
                    collectorNumber: CollectorNumber(full: "1", numerator: "1", denominator: "100", numeric: 1),
                    sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil))
                try RecordMappers.record(from: card).insert(writer)
            }
        }
        let remote = Deck(name: "Remote")
        let unchanged = Deck(name: "New")
        let plan = try UserDataReadOnlyBootstrap.plan(remote: try [
            SyncEnvelopeMapper.envelope(deck: remote, updatedAt: now), SyncEnvelopeMapper.envelope(deck: unchanged, updatedAt: now),
            ownership("accepted", 3), ownership("changed", 4), ownership("missing-catalog", 5)
        ], localDecks: [], localOwnership: [], catalogVariantIDs: Set(visible + ["missing-catalog"]), now: now)
        let edited = Deck(id: remote.id, name: "Locally edited")
        try await repo.save(edited)
        try await db.cardOwnershipRepository.save(.init(variantID: "changed", copiesCount: 9))
        let first = try await UserDataReadOnlyBootstrap.importMissing(plan, deckRepository: repo, database: db)
        #expect(first == .init(insertedDecks: 1, insertedOwnership: 1))
        #expect(try await repo.deck(id: remote.id) == edited)
        #expect(try await repo.deck(id: unchanged.id) == unchanged)
        #expect(try await db.cardOwnershipRepository.ownership(for: "changed")?.copiesCount == 9)
        #expect(try await db.cardOwnershipRepository.ownership(for: "accepted")?.copiesCount == 3)
        #expect(try await db.cardOwnershipRepository.ownership(for: "missing-catalog") == nil)
        #expect(try await UserDataReadOnlyBootstrap.importMissing(plan, deckRepository: repo, database: db) == .init(insertedDecks: 0, insertedOwnership: 0))
    }
}
