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

    public static let changeSubscriptionID = "PTLUserDataChanges-v1"

    /// Register only after the operating system registered this app for push
    /// and the engine verified the opted-in, bound account.
    func installChangeSubscription() async throws {
        if let existing = try? await database.subscription(for: Self.changeSubscriptionID),
           let subscription = existing as? CKRecordZoneSubscription,
           subscription.zoneID == zoneID,
           subscription.notificationInfo?.shouldSendContentAvailable == true { return }
        let subscription = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: Self.changeSubscriptionID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try await database.save(subscription)
    }

    public static func isChangeNotification(_ userInfo: [AnyHashable: Any]) -> Bool {
        CKNotification(fromRemoteNotificationDictionary: userInfo)?.subscriptionID == changeSubscriptionID
    }

    public func accountIdentity() async throws -> String? {
        try await container.userRecordID().recordName
    }

    public func push(_ records: [SyncRecordEnvelope], expected: [SyncRecordEnvelope], account: String?) async throws {
        guard !records.isEmpty else { return }
        guard let account, try await accountIdentity() == account else { throw CloudKitSyncConflict.accountChanged }
        try await ensureZoneExists()
        let current = try await fetchAllRecords()
        let relevant = current.filter { $0.recordType == Self.recordType }
        let grouped = Dictionary(grouping: relevant, by: { $0.recordID.recordName })
        let expectedByName = Dictionary(grouping: expected, by: { Self.recordName(for: $0.id) })
        var writes: [CKRecord] = []
        for envelope in records {
            let name = Self.recordName(for: envelope.id)
            let previous = expectedByName[name] ?? []
            let latest = grouped[name] ?? []
            let actual = latest.first.flatMap(Self.envelope(from:))
            guard previous.count <= 1, latest.count <= 1, actual == previous.first,
                  latest.isEmpty || actual != nil else { throw CloudKitSyncConflict.snapshotChanged }
            // Updating the fetched CKRecord preserves the server change tag.
            let record = latest.first ?? Self.record(from: envelope, zoneID: zoneID)
            Self.apply(envelope, to: record)
            writes.append(record)
        }
        // Each batch is atomic in the same private zone. Alias repairs always
        // fit in a single batch, so their primary and tombstones cannot split.
        for chunk in writes.chunked(into: 400) {
            guard try await accountIdentity() == account else { throw CloudKitSyncConflict.accountChanged }
            try await modify(records: chunk)
        }
    }

    /// Separate, explicitly invoked repair: no deck, profile or other data
    /// can be changed. All affected quantities must agree with local storage.
    public func normalizeOwnershipAliases(in store: AppDatabase) async throws -> Int {
        guard let account = try await accountIdentity() else { throw CloudKitSyncConflict.accountChanged }
        let snapshot = try await pull(since: nil)
        guard try await accountIdentity() == account else { throw CloudKitSyncConflict.accountChanged }
        let ids = Set(snapshot.filter { $0.kind == .ownership && !$0.isTombstone }.map(\.recordID))
        let aliases = try await store.dbWriter.read { try AnniversaryCatalogAliases.mapping(in: $0, referencedIDs: ids) }
        let local = try await store.cardOwnershipRepository.ownerships()
        let stamp = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.up))
        let writes = try OwnershipAliasNormalization(aliases: aliases).repair(remote: snapshot, local: local, now: stamp)
        guard !writes.isEmpty else { return 0 }
        // Rechecking local quantities protects edits made during the pull.
        let freshLocal = try await store.cardOwnershipRepository.ownerships()
        let freshWrites = try OwnershipAliasNormalization(aliases: aliases).repair(remote: snapshot, local: freshLocal,
                                                                                     now: stamp)
        guard writes == freshWrites else { throw CloudKitSyncConflict.snapshotChanged }
        try await push(writes, expected: snapshot, account: account)
        let verified = try await pull(since: nil)
        let byID = Dictionary(grouping: verified, by: \.id)
        guard writes.allSatisfy({ byID[$0.id] == [$0] }) else { throw CloudKitSyncConflict.verificationFailed }
        return writes.filter(\.isTombstone).count
    }

    /// Full-zone pull. The dataset is one player's records, so fetching the
    /// whole zone each sync is cheap and keeps merge semantics simple:
    /// absence really means absence. `since` filters client-side.
    public func pull(since: Date?) async throws -> [SyncRecordEnvelope] {
        try await pullStrictSnapshot(since: since)
    }

    fileprivate func pullStrictSnapshot(since: Date?) async throws -> [SyncRecordEnvelope] {
        let records = try await fetchAllRecords()
        let knownRecords = records.filter { $0.recordType == Self.recordType }
        let envelopes = knownRecords.compactMap { record -> SyncRecordEnvelope? in
            guard let envelope = Self.envelope(from: record),
                  record.recordID.recordName == Self.recordName(for: envelope.id) else { return nil }
            return envelope
        }
        guard envelopes.count == knownRecords.count, Set(envelopes.map(\.id)).count == envelopes.count else {
            throw CloudKitReadOnlySnapshotError.malformedRecord
        }
        guard let since else { return envelopes }
        return envelopes.filter { $0.updatedAt > since }
    }

    // MARK: - Record mapping (internal for tests)

    static func record(from envelope: SyncRecordEnvelope, zoneID: CKRecordZone.ID) -> CKRecord {
        let recordID = CKRecord.ID(recordName: recordName(for: envelope.id), zoneID: zoneID)
        let record = CKRecord(recordType: recordType, recordID: recordID)
        apply(envelope, to: record)
        return record
    }

    private static func apply(_ envelope: SyncRecordEnvelope, to record: CKRecord) {
        record["kind"] = envelope.kind.rawValue as CKRecordValue
        record["entityID"] = envelope.recordID as CKRecordValue
        record["updatedAt"] = envelope.updatedAt as CKRecordValue
        record["deletedAt"] = envelope.deletedAt.map { $0 as CKRecordValue }
        record["payload"] = envelope.payload as CKRecordValue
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
        operation.savePolicy = .ifServerRecordUnchanged
        operation.isAtomic = true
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
        var deletedCount: Int = 0
    }

    fileprivate func fetchZoneChanges(since token: CKServerChangeToken?, metadataOnly: Bool = false) async throws -> ZoneChangesPage {
        let options = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
        options.previousServerChangeToken = token
        if metadataOnly { options.desiredKeys = [] }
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
            operation.recordWithIDWasDeletedBlock = { _, _ in collector.deleted() }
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
    private var deletedCount = 0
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

    func deleted() {
        lock.lock()
        deletedCount += 1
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
            records: records, changeToken: changeToken, moreComing: moreComing, deletedCount: deletedCount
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

public enum CloudKitSyncConflict: Error, LocalizedError {
    case accountChanged, snapshotChanged, verificationFailed, legacyAliases, unboundAccount, bootstrapMismatch, localChanged
    public var errorDescription: String? {
        switch self {
        case .accountChanged: return "Account iCloud cambiato. Sincronizzazione interrotta."
        case .snapshotChanged: return "Dati iCloud modificati contemporaneamente. Ripeti la sincronizzazione."
        case .verificationFailed: return "Verifica dopo la scrittura non riuscita. Controlla lo snapshot prima di riprovare."
        case .legacyAliases: return "Normalizza le varianti storiche prima della sincronizzazione."
        case .unboundAccount: return "Non è possibile collegare in sicurezza lo stato precedente all’account iCloud."
        case .bootstrapMismatch: return "Prima sincronizzazione sospesa: i dati locali e cloud non coincidono più."
        case .localChanged: return "Dati locali modificati durante la sincronizzazione. Ripeti il controllo."
        }
    }
}

/// Lightweight foreground change detection. Tokens are process-local and
/// account-bound. Only metadata is pulled on idle ticks, never card payloads.
/// Full snapshot reconciliation and conditional writes remain in the engine.
public actor CloudKitUserDataChangeMonitor: UserDataRemoteChangeMonitor {
    private let provider: CloudKitUserDataSyncProvider
    private var token: CKServerChangeToken?
    private var account: String?

    public init(provider: CloudKitUserDataSyncProvider = .init()) {
        self.provider = provider
    }

    public func hasChanges(boundAccount: String?) async throws -> Bool {
        guard let boundAccount else { return true } // first binding belongs to the engine
        let identity = try await provider.accountIdentity()
        guard identity == boundAccount else {
            token = nil
            throw CloudKitSyncConflict.accountChanged
        }
        if identity != account { token = nil; account = identity }
        var cursor = token
        var changed = cursor == nil
        do {
            repeat {
                let page = try await provider.fetchZoneChanges(since: cursor, metadataOnly: true)
                changed = changed || !page.records.isEmpty || page.deletedCount > 0
                cursor = page.changeToken
                if !page.moreComing { break }
                try Task.checkCancellation()
            } while true
            guard try await provider.accountIdentity() == identity else {
                token = nil
                throw CloudKitSyncConflict.accountChanged
            }
            token = cursor
            return changed
        } catch let error as CKError where error.code == .changeTokenExpired || error.code == .zoneNotFound {
            token = nil
            return true
        }
    }
}
