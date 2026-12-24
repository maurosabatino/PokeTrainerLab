import CloudKit
import Foundation
import PokeTrainerLabDomain

/// CloudKit implementation of `UserDataSyncProvider`: one record type in a
/// custom zone of the user's private database. Tombstones are ordinary
/// records with `deletedAt` set, never CloudKit deletions, so a deletion
/// carries the timestamp conflict resolution needs.
///
/// The container identifier must match the iCloud entitlement declared in
/// `Resources/PokeTrainerLab.entitlements` and be registered in the Apple
/// Developer portal; see `Docs/03 Architecture/iCloud Sync.md`. Nothing here
/// runs until the user opts in, so a build without the entitlement or an
/// account keeps working with sync honestly off.
public struct CloudKitUserDataSyncProvider: UserDataSyncProvider {
    public static let containerIdentifier = "iCloud.com.maurosabatino.poketrainerlab"
    static let zoneName = "PTLUserData"
    static let recordType = "PTLSyncRecord"

    private let configuredContainerIdentifier: String

    public init(containerIdentifier: String = CloudKitUserDataSyncProvider.containerIdentifier) {
        configuredContainerIdentifier = containerIdentifier
    }

    // Creating the container checks entitlements, so defer it until sync is requested.
    private var container: CKContainer { CKContainer(identifier: configuredContainerIdentifier) }
    private var database: CKDatabase { container.privateCloudDatabase }
    private var zoneID: CKRecordZone.ID { CKRecordZone.ID(zoneName: Self.zoneName) }

    public func availability() async -> UserDataSyncAvailability {
        do {
            switch try await container.accountStatus() {
            case .available:
                return .available
            case .noAccount:
                return .unavailable(reason: .noAccount)
            case .restricted:
                return .unavailable(reason: .restricted)
            case .couldNotDetermine, .temporarilyUnavailable:
                return .unavailable(reason: .accountUnknown)
            @unknown default:
                return .unavailable(reason: .accountUnknown)
            }
        } catch {
            return .unavailable(reason: Self.reason(for: error))
        }
    }

    public func push(_ records: [SyncRecordEnvelope]) async throws {
        guard !records.isEmpty else { return }
        try await ensureZoneExists()
        // CloudKit caps one modify operation at 400 records.
        for chunk in records.chunked(into: 400) {
            let ckRecords = chunk.map { Self.record(from: $0, zoneID: zoneID) }
            try await modify(records: ckRecords)
        }
    }

    /// Full-zone pull. The dataset is one player's records, so fetching the
    /// whole zone each sync is cheap and keeps merge semantics simple:
    /// absence really means absence. `since` filters client-side.
    public func pull(since: Date?) async throws -> [SyncRecordEnvelope] {
        let records = try await fetchAllRecords()
        let envelopes = records.compactMap(Self.envelope(from:))
        guard let since else { return envelopes }
        return envelopes.filter { $0.updatedAt > since }
    }

    fileprivate func pullStrictSnapshot(since: Date?) async throws -> [SyncRecordEnvelope] {
        let records = try await fetchAllRecords()
        let knownRecords = records.filter { $0.recordType == Self.recordType }
        let envelopes = knownRecords.compactMap(Self.envelope(from:))
        guard envelopes.count == knownRecords.count else { throw CloudKitReadOnlySnapshotError.malformedRecord }
        guard let since else { return envelopes }
        return envelopes.filter { $0.updatedAt > since }
    }

    // MARK: - Record mapping (internal for tests)

    static func record(from envelope: SyncRecordEnvelope, zoneID: CKRecordZone.ID) -> CKRecord {
        let recordID = CKRecord.ID(recordName: recordName(for: envelope.id), zoneID: zoneID)
        let record = CKRecord(recordType: recordType, recordID: recordID)
        record["kind"] = envelope.kind.rawValue as CKRecordValue
        record["entityID"] = envelope.recordID as CKRecordValue
        record["updatedAt"] = envelope.updatedAt as CKRecordValue
        if let deletedAt = envelope.deletedAt {
            record["deletedAt"] = deletedAt as CKRecordValue
        }
        record["payload"] = envelope.payload as CKRecordValue
        return record
    }

    static func envelope(from record: CKRecord) -> SyncRecordEnvelope? {
        guard record.recordType == recordType,
              let kindRaw = record["kind"] as? String,
              let kind = SyncRecordKind(rawValue: kindRaw),
              let recordID = record["entityID"] as? String,
              let updatedAt = record["updatedAt"] as? Date,
              let payload = record["payload"] as? Data else {
            return nil
        }
        return SyncRecordEnvelope(
            kind: kind,
            recordID: recordID,
            updatedAt: updatedAt,
            deletedAt: record["deletedAt"] as? Date,
            payload: payload
        )
    }

    /// Envelope ids contain `:` and variant ids may contain characters
    /// CloudKit record names reject; base64url is deterministic and safe.
    static func recordName(for envelopeID: String) -> String {
        Data(envelopeID.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func reason(for error: Error) -> UserDataSyncUnavailableReason {
        guard let ckError = error as? CKError else { return .containerUnavailable }
        switch ckError.code {
        case .notAuthenticated:
            return .noAccount
        case .permissionFailure:
            return .restricted
        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited:
            return .accountUnknown
        default:
            return .containerUnavailable
        }
    }

    // MARK: - Operations

    private func ensureZoneExists() async throws {
        let zone = CKRecordZone(zoneID: zoneID)
        let operation = CKModifyRecordZonesOperation(
            recordZonesToSave: [zone],
            recordZoneIDsToDelete: nil
        )
        operation.qualityOfService = .userInitiated
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            operation.modifyRecordZonesResultBlock = { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            database.add(operation)
        }
    }

    private func modify(records: [CKRecord]) async throws {
        let operation = CKModifyRecordsOperation(recordsToSave: records, recordIDsToDelete: nil)
        // The engine already resolved conflicts; overwrite unconditionally.
        operation.savePolicy = .allKeys
        operation.isAtomic = false
        operation.qualityOfService = .userInitiated
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            operation.modifyRecordsResultBlock = { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            database.add(operation)
        }
    }

    private func fetchAllRecords() async throws -> [CKRecord] {
        var allRecords: [CKRecord] = []
        var changeToken: CKServerChangeToken?
        var moreComing = true
        while moreComing {
            let page = try await fetchZoneChanges(since: changeToken)
            allRecords.append(contentsOf: page.records)
            changeToken = page.changeToken
            moreComing = page.moreComing
        }
        return allRecords
    }

    struct ZoneChangesPage {
        let records: [CKRecord]
        let changeToken: CKServerChangeToken?
        let moreComing: Bool
    }

    private func fetchZoneChanges(since token: CKServerChangeToken?) async throws -> ZoneChangesPage {
        let options = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
        options.previousServerChangeToken = token
        let operation = CKFetchRecordZoneChangesOperation(
            recordZoneIDs: [zoneID],
            configurationsByRecordZoneID: [zoneID: options]
        )
        operation.fetchAllChanges = false
        operation.qualityOfService = .userInitiated
        let collector = ZoneChangesCollector()
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ZoneChangesPage, Error>) in
            operation.recordWasChangedBlock = { _, result in
                switch result {
                case .success(let record): collector.append(record)
                case .failure(let error): collector.fail(error)
                }
            }
            operation.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let fetchResult):
                    collector.finish(
                        changeToken: fetchResult.serverChangeToken,
                        moreComing: fetchResult.moreComing
                    )
                case .failure(let error):
                    collector.fail(error)
                }
            }
            operation.fetchRecordZoneChangesResultBlock = { result in
                switch result {
                case .success:
                    // An operation reporting success can still contain a
                    // per-zone or per-record failure. Never treat that as a
                    // complete snapshot (particularly not an empty cloud).
                    if let failure = collector.error {
                        if token == nil, let ckError = failure as? CKError, ckError.code == .zoneNotFound {
                            continuation.resume(returning: ZoneChangesPage(records: [], changeToken: nil, moreComing: false))
                        } else { continuation.resume(throwing: failure) }
                    } else { continuation.resume(returning: collector.page) }
                case .failure(let error):
                    if token == nil, let ckError = error as? CKError, ckError.code == .zoneNotFound {
                        continuation.resume(returning: ZoneChangesPage(
                            records: [], changeToken: nil, moreComing: false
                        ))
                    } else {
                        continuation.resume(throwing: collector.error ?? error)
                    }
                }
            }
            database.add(operation)
        }
    }
}

/// Collects operation callbacks, which CloudKit may deliver on any queue.
private final class ZoneChangesCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var records: [CKRecord] = []
    private var changeToken: CKServerChangeToken?
    private var moreComing = false
    private var failure: Error?
    var error: Error? {
        lock.lock()
        defer { lock.unlock() }
        return failure
    }

    func append(_ record: CKRecord) {
        lock.lock()
        records.append(record)
        lock.unlock()
    }

    func finish(changeToken: CKServerChangeToken?, moreComing: Bool) {
        lock.lock()
        self.changeToken = changeToken
        self.moreComing = moreComing
        lock.unlock()
    }

    func fail(_ error: Error) {
        lock.lock()
        if failure == nil { failure = error }
        lock.unlock()
    }

    var page: CloudKitUserDataSyncProvider.ZoneChangesPage {
        lock.lock()
        defer { lock.unlock() }
        return CloudKitUserDataSyncProvider.ZoneChangesPage(
            records: records, changeToken: changeToken, moreComing: moreComing
        )
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}

/// Structurally read-only provider: no modify operation, no push method.
public struct CloudKitReadOnlySnapshotProvider: UserDataSyncReadProvider {
    private let provider: CloudKitUserDataSyncProvider
    public init(containerIdentifier: String = CloudKitUserDataSyncProvider.containerIdentifier) {
        provider = CloudKitUserDataSyncProvider(containerIdentifier: containerIdentifier)
    }
    public func availability() async -> UserDataSyncAvailability { await provider.availability() }
    public func pull(since: Date?) async throws -> [SyncRecordEnvelope] { try await provider.pullStrictSnapshot(since: since) }
}
public enum CloudKitReadOnlySnapshotError: Error, LocalizedError {
    case malformedRecord
    public var errorDescription: String? { "Snapshot CloudKit incompleto: record con struttura non valida." }
}
