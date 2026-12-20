import XCTest
@testable import PokeTrainerLabData
import PokeTrainerLabDomain

final class DeepCollectionRepositoryTests: XCTestCase {
    private func makeRepository() throws -> (FileDeepCollectionRepository, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = directory.appendingPathComponent("deep-collection.json")
        return (FileDeepCollectionRepository(fileURL: url), url)
    }

    func test_missingArchiveReadsAsEmptyUnassignedLibrary() async throws {
        let (repository, _) = try makeRepository()
        let locations = try await repository.locations()
        let ledger = try await repository.ledgerEntries()
        XCTAssertTrue(locations.isEmpty)
        XCTAssertTrue(ledger.isEmpty)
    }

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
        XCTAssertEqual(locations.map(\.name), ["Binder A"])
        XCTAssertEqual(placements.first?.quantity, 2)
        XCTAssertEqual(ledger.count, 1)

        do {
            try await reopened.appendLedger([
                LedgerEntry(id: entry.id, variantID: "v1", kind: .sale, quantity: 2)
            ])
            XCTFail("append-only rewrite must throw")
        } catch let error as DeepCollectionError {
            XCTAssertEqual(error, .appendOnlyConflict(entryID: entry.id))
        }
    }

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
        XCTAssertEqual(Set(stored), [kept, added])
    }

    func test_sweepSessionResumesAndBackupMerges() async throws {
        let (repository, url) = try makeRepository()
        let session = SweepScanSession(items: [
            SweepScanItem(variantID: "v1", displayName: "Carta", sightings: 2)
        ])
        try await repository.saveSweepSession(session)

        let reopened = FileDeepCollectionRepository(fileURL: url)
        let sessions = try await reopened.sweepSessions()
        XCTAssertEqual(sessions.first?.id, session.id)
        XCTAssertEqual(sessions.first?.items.first?.isDuplicate, true)

        let backup = try await reopened.deepCollectionBackup()
        let (other, _) = try makeRepository()
        try await other.mergeDeepCollectionBackup(backup)
        let mergedSessions = try await other.sweepSessions()
        XCTAssertEqual(mergedSessions.count, 1)
    }
}
