import Foundation
import GRDB
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

struct OwnershipAliasNormalizationTests {
    private let stamp = Date(timeIntervalSince1970: 1_800_000_000)
    private let it = CardLanguage.italian.identifier
    private let en = CardLanguage.english.identifier

    @Test func ninetyEightLegacyRowsRepairAtomicallyWithoutChangingCopies() throws {
        var aliases: [String: OwnershipAlias] = [:]
        var raw: [CardOwnership] = []
        for index in 0..<98 {
            let base = "printing-\(index)_it-IT"
            let alias = base + (index < 85 ? "__dex_686f6c6f" : "__holo")
            aliases[alias] = .init(primaryID: base, language: it)
            raw.append(.init(variantID: base, copiesByLanguage: [it: 1, en: 2], updatedAt: stamp.addingTimeInterval(-4)))
            raw.append(.init(variantID: alias, copiesCount: 1, updatedAt: stamp.addingTimeInterval(-2)))
        }
        raw.append(.init(variantID: "actual-distinct-stamped", copiesCount: 3))
        let service = OwnershipAliasNormalization(aliases: aliases)
        let local = try service.projection(raw)
        let envelopes = try raw.map { try SyncEnvelopeMapper.envelope(ownership: $0, updatedAt: $0.updatedAt ?? stamp) }
        let changes = try service.repair(remote: envelopes, local: local, now: stamp)
        #expect(changes.count == 196)
        #expect(changes.filter(\.isTombstone).count == 98)
        #expect(changes.filter { !$0.isTombstone }.allSatisfy { $0.updatedAt == stamp.addingTimeInterval(-2) })
        #expect(!changes.contains { $0.recordID == "actual-distinct-stamped" })
        let merged = Dictionary((envelopes + changes).map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let live = try merged.values.filter { !$0.isTombstone }.map(SyncEnvelopeMapper.ownership(from:))
        #expect(live.count == 99)
        #expect(live.reduce(0) { $0 + $1.copiesCount } == raw.reduce(0) { $0 + $1.copiesCount })
        #expect(live.filter { $0.id != "actual-distinct-stamped" }.allSatisfy { $0.copiesByLanguage == [it: 2, en: 2] })
        #expect(try service.repair(remote: Array(merged.values), local: local, now: stamp).isEmpty)
    }

    @Test func refusesConflictingQuantitiesDuplicateIdentitiesAndDeletedPrimary() throws {
        let service = OwnershipAliasNormalization(aliases: ["alias": .init(primaryID: "primary", language: it)])
        let alias = try SyncEnvelopeMapper.envelope(ownership: .init(variantID: "alias", copiesCount: 1), updatedAt: stamp)
        let base = try SyncEnvelopeMapper.envelope(ownership: .init(variantID: "primary", copiesCount: 2), updatedAt: stamp)
        let matching = [CardOwnership(variantID: "primary", copiesByLanguage: [it: 3])]
        #expect(throws: OwnershipAliasNormalizationError.conflictingLocalCopies) {
            try service.repair(remote: [alias, base], local: [.init(variantID: "primary", copiesCount: 4)], now: stamp)
        }
        #expect(throws: OwnershipAliasNormalizationError.ambiguousSnapshot) {
            try service.repair(remote: [alias, alias, base], local: matching, now: stamp)
        }
        let deleted = SyncRecordEnvelope(kind: .ownership, recordID: "primary", updatedAt: stamp, deletedAt: stamp, payload: Data())
        #expect(throws: OwnershipAliasNormalizationError.primaryDeleted) {
            try service.repair(remote: [alias, deleted], local: matching, now: stamp)
        }
    }

    @Test func realRepositoriesRejectConcurrentLocalEditsBeforeApplyingRemote() async throws {
        let database = try AppDatabase.inMemory()
        let repository = try #require(database.cardOwnershipRepository as? GRDBCardOwnershipRepository)
        let id = "printing_it-IT"
        let earlier = CardOwnership(variantID: id, copiesCount: 2)
        let edited = CardOwnership(variantID: id, copiesCount: 5)
        let expected = try SyncEnvelopeMapper.envelope(ownership: earlier, updatedAt: stamp)
        try await repository.save(edited)
        await #expect(throws: CloudKitSyncConflict.localChanged) {
            try await repository.applyCloudOwnership(upserts: [.init(variantID: id, copiesCount: 3)],
                                                     deletes: [], expected: [expected.id: expected])
        }
        #expect(try await repository.ownership(for: id)?.copiesCount == 5)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let decks = FileDeckRepository(fileURL: root.appendingPathComponent("decks.json"))
        let oldDeck = Deck(name: "Old")
        let editedDeck = Deck(id: oldDeck.id, name: "Locally edited")
        let deckExpectation = try SyncEnvelopeMapper.envelope(deck: oldDeck, updatedAt: stamp)
        try await decks.save(editedDeck)
        await #expect(throws: CloudKitSyncConflict.localChanged) {
            try await decks.applyCloudDecks(upserts: [], deletes: [oldDeck.id], expected: [deckExpectation.id: deckExpectation])
        }
        #expect(try await decks.deck(id: oldDeck.id) == editedDeck)
    }

    @Test func previewUsesCatalogEvidenceForUnmaterializedDexAliasAndDoesNotMutate() async throws {
        let db = try AppDatabase.inMemory()
        let id = "30th-010_it-IT"
        let identity = CardIdentity(variantID: id, functionalCardID: "fixture", deckLimitID: "fixture", localizedNameKey: "fixture")
        let base = PokemonCard(id: id, identity: identity,
            name: "Fixture", cardType: .pokemon, language: .italian, setCode: "30th",
            collectorNumber: CollectorNumber(full: "010", numerator: "010", denominator: "128", numeric: 10),
            foil: CardFoil(type: "normal+stamp-30th-anniversary"), sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: URL(string: "https://assets.tcgdex.net/it/me/30th/010/high.webp")))
        try await db.dbWriter.write { try RecordMappers.record(from: base).insert($0) }
        let aliasID = DexDerivedPrinting.identifier(baseID: id, finish: "Holo")
        let alias = try #require(DexDerivedPrinting(variantID: aliasID)?.materialize(from: base))
        let map = try await db.dbWriter.read { try AnniversaryCatalogAliases.mapping(in: $0, derived: [alias]) }
        #expect(map[aliasID] == .init(primaryID: id, language: it))
        let guardMapping = try await db.dbWriter.read { try AnniversaryCatalogAliases.mapping(in: $0, referencedIDs: [aliasID]) }
        #expect(guardMapping == map)
        #expect(try await db.catalogVariantIDs() == [id])
        let raw = try [SyncEnvelopeMapper.envelope(ownership: .init(variantID: aliasID, copiesCount: 1), updatedAt: stamp),
                       SyncEnvelopeMapper.envelope(ownership: .init(variantID: id, copiesCount: 2), updatedAt: stamp)]
        let plan = try UserDataReadOnlyBootstrap.plan(remote: raw,
            localDecks: [], localOwnership: [.init(variantID: id, copiesByLanguage: [it: 3])],
            catalogVariantIDs: [id], now: stamp, derivedPrintings: [alias], aliases: map)
        #expect(plan.report.legacyOwnershipAliases == 1)
        #expect(plan.report.matchingOwnership == 1)
        #expect(plan.report.remoteCopies == 3)
        #expect(plan.report.importableCopies == 0)
        #expect(try await db.catalogVariantIDs() == [id])
    }
}
