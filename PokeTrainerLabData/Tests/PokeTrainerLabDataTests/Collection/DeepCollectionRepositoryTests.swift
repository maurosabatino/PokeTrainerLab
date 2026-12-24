import Foundation
import Testing
@testable import PokeTrainerLabData
import PokeTrainerLabDomain

@Suite(.serialized)
final class DeepCollectionRepositoryTests {
    private func makeRepository() throws -> (FileDeepCollectionRepository, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = directory.appendingPathComponent("deep-collection.json")
        return (FileDeepCollectionRepository(fileURL: url), url)
    }

    @Test
    func test_missingArchiveReadsAsEmptyUnassignedLibrary() async throws {
        let (repository, _) = try makeRepository()
        let locations = try await repository.locations()
        let ledger = try await repository.ledgerEntries()
        #expect(locations.isEmpty)
        #expect(ledger.isEmpty)
    }

    @Test
    func test_roundTripAndAppendOnlyLedger() async throws {
        let (repository, url) = try makeRepository()
        let location = StorageLocation(name: "Binder A", kind: .binder)
        try await repository.saveLocation(location)
        try await repository.savePlacements(
            [CopyPlacement(
                variantID: "v1", locationID: location.id,
                positionLabel: "pagina 3", quantity: 2
            )],
            for: "v1"
        )
        let entry = LedgerEntry(
            variantID: "v1", kind: .purchase, quantity: 2,
            locationID: location.id
        )
        try await repository.appendLedger([entry])
        try await repository.appendLedger([entry])

        let reopened = FileDeepCollectionRepository(fileURL: url)
        let locations = try await reopened.locations()
        let placements = try await reopened.placements()
        let ledger = try await reopened.ledgerEntries()
        #expect((locations.map(\.name)) == ["Binder A"])
        #expect((placements.first?.quantity) == 2)
        #expect((ledger.count) == 1)

        do {
            try await reopened.appendLedger([
                LedgerEntry(id: entry.id, variantID: "v1", kind: .sale, quantity: 2)
            ])
            Issue.record(Comment(rawValue: "append-only rewrite must throw"))
        } catch let error as DeepCollectionError {
            #expect(error == .appendOnlyConflict(entryID: entry.id))
        }
    }

    @Test
    func test_batchPlacementReplacementClearsRequestedRowsAndKeepsUnrelatedRows() async throws {
        let (repository, url) = try makeRepository()
        let location = StorageLocation(name: "Binder", kind: .binder)
        try await repository.saveLocation(location)
        let old = CopyPlacement(variantID: "old", locationID: location.id, quantity: 1)
        let kept = CopyPlacement(variantID: "kept", locationID: location.id, quantity: 2)
        try await repository.savePlacementsBatch(["old": [old], "kept": [kept]])

        let added = CopyPlacement(variantID: "added", locationID: location.id, quantity: 3)
        try await repository.savePlacementsBatch(["old": [], "added": [added]])

        let reopened = FileDeepCollectionRepository(fileURL: url)
        let stored = try await reopened.placements()
        #expect(Set(stored) == [kept, added])
    }

    @Test
    func test_sweepSessionResumesAndBackupMerges() async throws {
        let (repository, url) = try makeRepository()
        let session = SweepScanSession(items: [
            SweepScanItem(variantID: "v1", displayName: "Carta", sightings: 2)
        ])
        try await repository.saveSweepSession(session)

        let reopened = FileDeepCollectionRepository(fileURL: url)
        let sessions = try await reopened.sweepSessions()
        #expect((sessions.first?.id) == (session.id))
        #expect((sessions.first?.items.first?.isDuplicate) == true)

        let backup = try await reopened.deepCollectionBackup()
        let (other, _) = try makeRepository()
        try await other.mergeDeepCollectionBackup(backup)
        let mergedSessions = try await other.sweepSessions()
        #expect((mergedSessions.count) == 1)
    }
}
