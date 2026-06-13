import Foundation
import GRDB

struct OwnershipMigrationUseCase {
    let source: CardOwnershipRepository
    let database: AppDatabase
    let userDefaults: UserDefaults

    private let migrationKey = "ownershipMigrationCompleted_v1"

    func executeIfNeeded() async throws {
        guard !userDefaults.bool(forKey: migrationKey) else { return }
        let ownerships = try await source.ownerships()
        try await database.dbWriter.write { db in
            for ownership in ownerships {
                var record = CardOwnershipRecord(
                    variantID: ownership.variantID,
                    regularCount: ownership.copiesCount,
                    foilCount: 0,
                    etchedCount: 0
                )
                try record.upsert(db)
            }
        }
        userDefaults.set(true, forKey: migrationKey)
    }
}
