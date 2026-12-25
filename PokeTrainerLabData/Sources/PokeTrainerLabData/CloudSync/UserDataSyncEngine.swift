import Foundation
import PokeTrainerLabDomain

/// Repositories the sync engine reads and writes. A `nil` member means
/// that kind is unavailable on this device — the archive failed to
/// open, the deck repository fell back to volatile in-memory storage,
/// the database was quarantined and recreated empty, … Unavailable
/// kinds are excluded from the sync entirely: their remote records
/// are not applied, their local absence generates no tombstones, and
/// their last-synced state entries are preserved verbatim, so an
/// unavailable kind can never poison state or delete the cloud copy.
/// Deck notes and matchup assessments are collected per deck, so they
/// also count as unavailable when the deck repository is.
public struct UserDataSyncRepositories: Sendable {
    public let deck: DeckRepository?
    public let deckNote: DeckNoteRepository?
    public let ownership: CardOwnershipRepository?
    public let match: MatchRecordRepository?
    public let matchup: MatchupMatrixRepository?
    public let variant: DeckVariantRepository?
    public let profile: (any UserProfileRepository)?

    public init(
        deck: DeckRepository?,
        deckNote: DeckNoteRepository?,
        ownership: CardOwnershipRepository?,
        match: MatchRecordRepository?,
        matchup: MatchupMatrixRepository?,
        variant: DeckVariantRepository?,
        profile: (any UserProfileRepository)?
    ) {
        self.deck = deck
        self.deckNote = deckNote
        self.ownership = ownership
        self.match = match
        self.matchup = matchup
        self.variant = variant
        self.profile = profile
    }
}

/// Opt-in sync engine over a `UserDataSyncProvider` (CloudKit in the app,
/// a fake in tests).
///
/// One sync: pull every remote envelope, validate each one (invalid
/// records are isolated — neither applied nor pushed over, and they
/// never block the rest), collect local envelopes, merge with
/// `SyncConflictResolver` (the only merge rule), apply remote winners
/// locally, push local winners that differ from remote, then persist
/// the last-synced state. Nothing runs — and the provider is never
/// touched — until `setEnabled(true)` succeeds.
///
/// Safety rules beyond the merge:
/// - Unavailable kinds (nil repository) and kinds whose repository
///   failed mid-sync ("suspect" kinds, persisted in state) never
///   generate tombstones from local absence and never advance state;
///   an archive that recovered to empty after corruption therefore
///   cannot wipe the cloud copy. Remote records of a suspect kind
///   still apply, so iCloud can repopulate a lost archive.
/// - Opting out during a sync bumps a generation token; the running
///   sync checks it after every await and before apply/push/state
///   save, and aborts without pushing or advancing state. A batch
///   already in flight when the user opts out may still land locally
///   (and a push already in flight may still upload); state is not
///   advanced either way, so the next sync re-merges idempotently.
/// - A state-save failure is propagated as a failed sync, never
///   reported as success.
///
/// Effective timestamps: ownership uses its real `updated_at`; note and
/// matchup use their entity `updatedAt`; match uses `playedAt` and variant
/// `createdAt`/`archivedAt` as a floor. An edit since the last sync (payload
/// hash changed) stamps `now`. Records of unknown age (deck, profile,
/// ownership migrated from schema v1) lose against any remote record and
/// are stamped `now` only when the cloud has no counterpart, so enabling
/// sync on a second device cannot overwrite real edits with stale data.
/// Future timestamps from a skewed clock are clamped to `now` on both
/// sides, so they cannot win every future conflict.
public actor UserDataSyncEngineImpl: UserDataSyncEngine {
    private let provider: UserDataSyncProvider
    private let repositories: UserDataSyncRepositories
    private let stateStore: UserDataSyncStateStore
    private let clock: UserDataSyncClock
    private let logger: AppLogger?
    private let ownershipCatalog: AppDatabase?
    private let requireEquivalentFirstSync: Bool
    private let resolver = SyncConflictResolver()

    private var state: UserDataSyncState
    private var currentStatus: UserDataSyncStatus {
        didSet {
            if oldValue != currentStatus {
                NotificationCenter.default.post(name: .userDataSyncStatusChanged, object: nil)
            }
        }
    }
    private var isSyncing = false
    /// Bumped by every `setEnabled` call. A sync pass captures the
    /// generation it started under and aborts as soon as it changes,
    /// so an opt-out (or a fresh opt-in) during a sync always wins
    /// over the pass already in flight.
    private var generation: UInt64 = 0

    public init(
        provider: UserDataSyncProvider,
        repositories: UserDataSyncRepositories,
        stateStore: UserDataSyncStateStore,
        clock: UserDataSyncClock = SystemUserDataSyncClock(),
        logger: AppLogger? = nil, ownershipCatalog: AppDatabase? = nil, requireEquivalentFirstSync: Bool = false
    ) {
        self.provider = provider
        self.repositories = repositories
        self.stateStore = stateStore
        self.clock = clock
        self.logger = logger
        self.ownershipCatalog = ownershipCatalog
        self.requireEquivalentFirstSync = requireEquivalentFirstSync
        state = stateStore.load()
        currentStatus = state.isEnabled ? .idle(lastSyncAt: state.lastSyncAt) : .off
    }

    public func status() async -> UserDataSyncStatus {
        currentStatus
    }

    public func isEnabled() async -> Bool { state.isEnabled }

    public func boundAccountIdentity() async -> String? { state.isEnabled ? state.accountIdentity : nil }

    /// A deliberate local database reset is not a cloud collection deletion.
    /// Persist the paused, suspect state BEFORE allowing the caller to wipe.
    public func prepareForLocalOwnershipReset() throws {
        generation &+= 1
        state.isEnabled = false
        var suspect = Set(state.suspectKinds ?? [])
        suspect.insert(.ownership)
        state.suspectKinds = suspect.sorted { $0.rawValue < $1.rawValue }
        currentStatus = .off
        try stateStore.save(state)
    }

    public func preparePushSubscription() async throws {
        guard state.isEnabled, state.lastSyncAt != nil,
              let account = state.accountIdentity,
              let cloud = provider as? CloudKitUserDataSyncProvider else { return }
        let passGeneration = generation
        guard try await cloud.accountIdentity() == account else { throw CloudKitSyncConflict.accountChanged }
        try checkGeneration(passGeneration)
        try await cloud.installChangeSubscription()
    }

    public func setEnabled(_ enabled: Bool) async -> UserDataSyncStatus {
        generation &+= 1
        let callGeneration = generation
        guard enabled else {
            // Opt-out is immediate and in-memory first: even if the
            // persisted flag cannot be written, this process stops
            // syncing now and the failure is surfaced, not hidden.
            state.isEnabled = false
            do {
                try stateStore.save(state)
                currentStatus = .off
            } catch {
                logger?.error("iCloud sync opt-out could not be persisted: \(error)")
                currentStatus = .failed(message: error.localizedDescription)
            }
            return currentStatus
        }
        switch await provider.availability() {
        case .available:
            // A newer toggle (opt-out included) superseded this call
            // while availability was being checked.
            guard callGeneration == generation else { return currentStatus }
            state.isEnabled = true
            do {
                try stateStore.save(state)
            } catch {
                // Do not upload under an opt-in that could not be
                // persisted; surface the failure instead.
                state.isEnabled = false
                logger?.error("iCloud sync opt-in could not be persisted: \(error)")
                currentStatus = .failed(message: error.localizedDescription)
                return currentStatus
            }
            return await syncNow()
        case .unavailable(let reason):
            guard callGeneration == generation else { return currentStatus }
            // Stay off: the toggle must not claim sync the device cannot do.
            state.isEnabled = false
            do {
                try stateStore.save(state)
                currentStatus = .unavailable(reason: reason)
            } catch {
                logger?.error("iCloud sync state could not be persisted: \(error)")
                currentStatus = .failed(message: error.localizedDescription)
            }
            logger?.warning("iCloud sync unavailable: \(reason.rawValue)")
            return currentStatus
        }
    }

    public func syncNow() async -> UserDataSyncStatus {
        guard state.isEnabled else {
            currentStatus = .off
            return currentStatus
        }
        guard !isSyncing else { return .syncing }
        isSyncing = true
        defer { isSyncing = false }

        // A pass interrupted by a generation change retries only when
        // the user re-enabled sync meanwhile; each retry therefore
        // corresponds to a real toggle, never a busy loop.
        while true {
            let passGeneration = generation
            currentStatus = .syncing
            switch await provider.availability() {
            case .available:
                break
            case .unavailable(let reason):
                if passGeneration == generation {
                    currentStatus = .unavailable(reason: reason)
                    return currentStatus
                }
                if state.isEnabled { continue }
                // The newer toggle owns the status (off/unavailable).
                return currentStatus
            }
            do {
                try checkGeneration(passGeneration)
                try await performSync(generation: passGeneration)
                currentStatus = .idle(lastSyncAt: state.lastSyncAt)
                return currentStatus
            } catch is SyncInterrupted {
                if state.isEnabled, passGeneration != generation {
                    continue
                }
                // The newer toggle owns the status (off/unavailable);
                // this interrupted pass must not overwrite it.
                return currentStatus
            } catch let failure as RepositoryFailure {
                // Abort the whole pass: nothing was pushed and state
                // entries were not advanced. Mark the kind suspect
                // (persisted) so a later empty-but-recovered archive
                // cannot tombstone the cloud copy.
                markSuspect(kinds: Self.suspectKinds(for: failure.kind))
                logger?.error(
                    "iCloud sync aborted, \(failure.kind.rawValue) repository failed: \(failure.underlying)"
                )
                currentStatus = .failed(message: failure.underlying.localizedDescription)
                return currentStatus
            } catch {
                logger?.error("iCloud sync failed: \(error)")
                currentStatus = .failed(message: error.localizedDescription)
                return currentStatus
            }
        }
    }

    // MARK: - Sync pass

    private func performSync(generation passGeneration: UInt64) async throws {
        let now = clock.now()
        let priorEntries = state.entries
        let suspectKinds = Set(state.suspectKinds ?? [])
        let unavailableKinds = self.unavailableKinds

        let account = try await provider.accountIdentity()
        try checkGeneration(passGeneration)
        if let bound = state.accountIdentity, bound != account { throw CloudKitSyncConflict.accountChanged }
        let remoteRaw = try await pullRemoteSnapshot()
        try checkGeneration(passGeneration)
        guard try await provider.accountIdentity() == account else { throw CloudKitSyncConflict.accountChanged }
        try checkGeneration(passGeneration)
        if let account, state.accountIdentity == nil {
            // Upgrade old opt-in state only if there is evidence that this is
            // the same existing account, rather than silently uploading it to
            // a new account following an Apple ID change.
            let legacyMatches = remoteRaw.contains { remote in
                guard !remote.isTombstone, let entry = priorEntries[remote.id], entry.deletedAt == nil else { return false }
                return entry.payloadHash == SyncEnvelopeMapper.payloadHash(remote.payload)
            }
            guard priorEntries.isEmpty || legacyMatches else { throw CloudKitSyncConflict.unboundAccount }
            state.accountIdentity = account
            try stateStore.save(state)
        }
        if let ownershipCatalog, repositories.ownership != nil {
            let ids = Set(remoteRaw.filter { $0.kind == .ownership && !$0.isTombstone }.map(\.recordID))
            let aliases = try await ownershipCatalog.dbWriter.read { try AnniversaryCatalogAliases.mapping(in: $0, referencedIDs: ids) }
            try checkGeneration(passGeneration)
            // Do not reintroduce a legacy alias after startup consolidated it.
            // Explicit atomic repair is separate from ordinary LWW merging.
            guard !remoteRaw.contains(where: { $0.kind == .ownership && !$0.isTombstone && aliases[$0.recordID] != nil }) else {
                throw CloudKitSyncConflict.legacyAliases
            }
        }

        // Validate before merge/apply. Invalid records are protected:
        // excluded from merge, never applied, never pushed over, no
        // tombstone generated for them, prior state entry preserved.
        var validRemote: [SyncRecordEnvelope] = []
        var invalidIDs: Set<String> = []
        // The resolver sees sanitized envelopes. Retain the fact that the
        // raw remote value differed so timestamp/payload sanitization can
        // heal an existing exact record even if it is the merge winner.
        var sanitizedRemoteIDs: Set<String> = []
        for envelope in remoteRaw {
            if unavailableKinds.contains(envelope.kind) {
                continue
            }
            switch SyncEnvelopeMapper.validated(envelope, now: now) {
            case .valid(let validated):
                validRemote.append(validated)
                if envelope.id == validated.id && envelope != validated {
                    sanitizedRemoteIDs.insert(validated.id)
                }
            case .invalid(let reason):
                invalidIDs.insert(
                    SyncEnvelopeMapper.canonicalID(kind: envelope.kind, recordID: envelope.recordID)
                )
                logger?.warning(
                    "iCloud sync skipping invalid \(envelope.kind.rawValue) record "
                        + "\(envelope.recordID): \(reason)"
                )
            }
        }
        // A valid duplicate of the same record wins over protection.
        invalidIDs.subtract(validRemote.map(\.id))
        let protectedIDs = invalidIDs

        let collected = try await collectLocal(
            now: now, unavailableKinds: unavailableKinds,
            suspectKinds: suspectKinds, protectedIDs: protectedIDs
        )
        try checkGeneration(passGeneration)
        let excludedKinds = collected.excludedKinds
        let local = collected.envelopes
        let localByID = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let mergeRemote = validRemote.filter { !excludedKinds.contains($0.kind) }
        let remoteByID = Dictionary(mergeRemote.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let bootstrap = requireEquivalentFirstSync && state.lastSyncAt == nil
        if bootstrap {
            // A second device must start from a verified equivalent snapshot.
            // Even changes arriving between preview and the first sync are
            // detected here. No initial upload, not even timestamp-only edits.
            let localLive = Dictionary(local.filter { !$0.isTombstone }.map { ($0.id, $0.payload) },
                                       uniquingKeysWith: { first, _ in first })
            let remoteLive = Dictionary(mergeRemote.filter { !$0.isTombstone }.map { ($0.id, $0.payload) },
                                        uniquingKeysWith: { first, _ in first })
            guard invalidIDs.isEmpty, excludedKinds.isEmpty, localLive == remoteLive else { throw CloudKitSyncConflict.bootstrapMismatch }
        }
        var merged = bootstrap ? mergeRemote : resolver.merge(local: local, remote: mergeRemote)
        // Unknown-age local records that won only because the cloud has no
        // counterpart get a real timestamp before they are pushed/stored.
        merged = merged.map { envelope in
            guard envelope.updatedAt == .distantPast,
                  remoteByID[envelope.id] == nil,
                  !envelope.isTombstone else {
                return envelope
            }
            return SyncRecordEnvelope(
                kind: envelope.kind, recordID: envelope.recordID,
                updatedAt: now, deletedAt: envelope.deletedAt, payload: envelope.payload
            )
        }

        // Orphan notes: the note's deck will not exist locally after
        // this sync (deleted, invalid, or never arrived). Applying
        // one would throw in the deck archive and block every other
        // record, so orphans are isolated instead: not applied, state
        // entry dropped (so no tombstone is ever generated for them),
        // remote copy left untouched. A local orphan winner is still
        // pushed, preserving the edit in the cloud for a device where
        // the deck exists.
        let finalDeckIDs = Set(
            merged.filter { $0.kind == .deck && !$0.isTombstone }.map(\.recordID)
        )
        var orphanIDs: Set<String> = []
        var orphanPush: [SyncRecordEnvelope] = []
        if !unavailableKinds.contains(.deck), !excludedKinds.contains(.deck) {
            var kept: [SyncRecordEnvelope] = []
            for envelope in merged {
                if envelope.kind == .deckNote, !envelope.isTombstone,
                   !finalDeckIDs.contains(envelope.recordID) {
                    orphanIDs.insert(envelope.id)
                    if remoteByID[envelope.id] != envelope {
                        orphanPush.append(envelope)
                    }
                    logger?.warning(
                        "iCloud sync skipping orphan deck note for missing deck \(envelope.recordID)"
                    )
                } else {
                    kept.append(envelope)
                }
            }
            merged = kept
        }
        let mergedByID = Dictionary(merged.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let toApply = merged.filter { localByID[$0.id] != $0 }
        guard try await provider.accountIdentity() == account else { throw CloudKitSyncConflict.accountChanged }
        try checkGeneration(passGeneration)
        let outcome = try await apply(
            toApply, expectedLocal: localByID, generation: passGeneration, suspectKinds: suspectKinds
        )
        try checkGeneration(passGeneration)
        if toApply.contains(where: {
            !outcome.skippedIDs.contains($0.id)
                && (localByID[$0.id]?.payload != $0.payload || localByID[$0.id]?.isTombstone != $0.isTombstone)
        }) {
            NotificationCenter.default.post(name: .userDataSyncDidApply, object: nil)
        }

        let toPush = bootstrap ? [] : merged.filter {
            (remoteByID[$0.id] != $0 || sanitizedRemoteIDs.contains($0.id))
                && !outcome.skippedIDs.contains($0.id)
        } + orphanPush
        if !toPush.isEmpty {
            do {
                try await provider.push(toPush, expected: remoteRaw, account: account)
            } catch {
                try checkGeneration(passGeneration)
                // A successfully applied remote winner is not a new local
                // edit when the later conditional push fails. Persist only
                // those applied payload hashes, leaving lastSyncAt unchanged.
                for envelope in toApply where remoteByID[envelope.id] == envelope && !outcome.skippedIDs.contains(envelope.id) {
                    state.entries[envelope.id] = .init(updatedAt: envelope.updatedAt,
                        payloadHash: SyncEnvelopeMapper.payloadHash(envelope.payload), deletedAt: envelope.deletedAt)
                }
                try stateStore.save(state)
                throw error
            }
        }
        // Final checkpoint: no await between here and the state save,
        // so an opt-out cannot interleave and be overwritten.
        try checkGeneration(passGeneration)

        let failedKinds = collected.failedSuspectKinds.union(outcome.failedSuspectKinds)
        let allOrphanIDs = orphanIDs.union(outcome.orphanIDs)
        var newEntries: [String: UserDataSyncState.Entry] = [:]
        for (id, entry) in priorEntries {
            if allOrphanIDs.contains(id) { continue }
            guard let kind = Self.kind(ofEntryID: id) else { continue }
            let keep = unavailableKinds.contains(kind)
                || excludedKinds.contains(kind)
                || failedKinds.contains(kind)
                || protectedIDs.contains(id)
                || outcome.skippedIDs.contains(id)
                || (suspectKinds.contains(kind) && mergedByID[id] == nil && entry.deletedAt == nil)
            if keep {
                newEntries[id] = entry
            }
        }
        for envelope in merged where !outcome.skippedIDs.contains(envelope.id) {
            newEntries[envelope.id] = UserDataSyncState.Entry(
                updatedAt: envelope.updatedAt,
                payloadHash: SyncEnvelopeMapper.payloadHash(envelope.payload),
                deletedAt: envelope.deletedAt
            )
        }

        // A suspect kind clears once it collected and applied cleanly
        // and no protected absent entry remains unaccounted for.
        var newSuspectKinds = suspectKinds.union(failedKinds)
        for kind in suspectKinds
        where !unavailableKinds.contains(kind)
            && !excludedKinds.contains(kind)
            && !failedKinds.contains(kind) {
            let hasProtectedAbsent = priorEntries.contains { id, entry in
                Self.kind(ofEntryID: id) == kind
                    && mergedByID[id] == nil
                    && entry.deletedAt == nil
                    && !allOrphanIDs.contains(id)
            }
            if !hasProtectedAbsent {
                newSuspectKinds.remove(kind)
            }
        }

        state = UserDataSyncState(
            isEnabled: true,
            lastSyncAt: now,
            entries: newEntries,
            suspectKinds: newSuspectKinds.isEmpty
                ? nil
                : newSuspectKinds.sorted { $0.rawValue < $1.rawValue },
            accountIdentity: account
        )
        // Propagate save failures as a failed sync. In-memory state
        // stays advanced: push/apply already happened, and if the
        // process dies before a successful save the older persisted
        // state simply re-merges and re-pushes idempotently.
        try stateStore.save(state)
        logger?.info(
            "iCloud sync done: applied \(toApply.count), pushed \(toPush.count), "
                + "invalid \(invalidIDs.count), orphan notes \(allOrphanIDs.count), "
                + "skipped \(outcome.skippedIDs.count)"
        )
    }

    private func pullRemoteSnapshot() async throws -> [SyncRecordEnvelope] {
        let interval = PerformanceSignpost.begin("UserDataSync.Pull")
        defer { PerformanceSignpost.end("UserDataSync.Pull", interval) }
        return try await provider.pull(since: nil)
    }

    // MARK: - Collect local

    private struct LocalRecord {
        let kind: SyncRecordKind
        let recordID: String
        /// Entity timestamp floor; `nil` means unknown age.
        let entityUpdatedAt: Date?
        let payload: Data

        var id: String { "\(kind.rawValue):\(recordID)" }
    }

    private struct Collected {
        let envelopes: [SyncRecordEnvelope]
        /// Kinds excluded from this pass because a suspect repository
        /// failed again (plus deck dependents). Their remote records
        /// and state entries are left exactly as found.
        let excludedKinds: Set<SyncRecordKind>
        let failedSuspectKinds: Set<SyncRecordKind>
    }

    private func collectLocal(
        now: Date,
        unavailableKinds: Set<SyncRecordKind>,
        suspectKinds: Set<SyncRecordKind>,
        protectedIDs: Set<String>
    ) async throws -> Collected {
        var records: [LocalRecord] = []
        var excludedKinds: Set<SyncRecordKind> = []
        var failedSuspectKinds: Set<SyncRecordKind> = []

        var decks: [Deck] = []
        var deckCollectSucceeded = false
        if let deckRepository = repositories.deck {
            do {
                decks = try await deckRepository.decks()
                for deck in decks {
                    let envelope = try SyncEnvelopeMapper.envelope(deck: deck, updatedAt: .distantPast)
                    records.append(LocalRecord(
                        kind: .deck, recordID: envelope.recordID,
                        entityUpdatedAt: nil, payload: envelope.payload
                    ))
                }
                deckCollectSucceeded = true
            } catch {
                try noteCollectFailure(
                    kind: .deck, error: error, suspectKinds: suspectKinds,
                    excludedKinds: &excludedKinds, failedSuspectKinds: &failedSuspectKinds
                )
                // Notes and assessments are collected per deck; with
                // no trustworthy deck list their absence is unknown,
                // never a deletion.
                excludedKinds.formUnion([.deckNote, .matchupAssessment])
            }
        }

        if deckCollectSucceeded, let deckNote = repositories.deckNote {
            do {
                for deck in decks {
                    if let note = try await deckNote.note(for: deck.id) {
                        let envelope = try SyncEnvelopeMapper.envelope(note: note, updatedAt: note.updatedAt)
                        records.append(LocalRecord(
                            kind: .deckNote, recordID: envelope.recordID,
                            entityUpdatedAt: note.updatedAt, payload: envelope.payload
                        ))
                    }
                }
            } catch {
                try noteCollectFailure(
                    kind: .deckNote, error: error, suspectKinds: suspectKinds,
                    excludedKinds: &excludedKinds, failedSuspectKinds: &failedSuspectKinds
                )
            }
        }

        if deckCollectSucceeded, let matchup = repositories.matchup {
            do {
                for deck in decks {
                    for entry in try await matchup.entries(deckID: deck.id) {
                        let envelope = try SyncEnvelopeMapper.envelope(
                            assessment: entry, updatedAt: entry.updatedAt
                        )
                        records.append(LocalRecord(
                            kind: .matchupAssessment, recordID: envelope.recordID,
                            entityUpdatedAt: entry.updatedAt, payload: envelope.payload
                        ))
                    }
                }
            } catch {
                try noteCollectFailure(
                    kind: .matchupAssessment, error: error, suspectKinds: suspectKinds,
                    excludedKinds: &excludedKinds, failedSuspectKinds: &failedSuspectKinds
                )
            }
        }

        if let variant = repositories.variant {
            do {
                for deckVariant in try await variant.allVariants() {
                    let floor = max(deckVariant.createdAt, deckVariant.archivedAt ?? deckVariant.createdAt)
                    let envelope = try SyncEnvelopeMapper.envelope(variant: deckVariant, updatedAt: floor)
                    records.append(LocalRecord(
                        kind: .deckVariant, recordID: envelope.recordID,
                        entityUpdatedAt: floor, payload: envelope.payload
                    ))
                }
            } catch {
                try noteCollectFailure(
                    kind: .deckVariant, error: error, suspectKinds: suspectKinds,
                    excludedKinds: &excludedKinds, failedSuspectKinds: &failedSuspectKinds
                )
            }
        }

        if let match = repositories.match {
            do {
                for matchRecord in try await match.matches() {
                    let envelope = try SyncEnvelopeMapper.envelope(
                        match: matchRecord, updatedAt: matchRecord.playedAt
                    )
                    records.append(LocalRecord(
                        kind: .match, recordID: envelope.recordID,
                        entityUpdatedAt: matchRecord.playedAt, payload: envelope.payload
                    ))
                }
            } catch {
                try noteCollectFailure(
                    kind: .match, error: error, suspectKinds: suspectKinds,
                    excludedKinds: &excludedKinds, failedSuspectKinds: &failedSuspectKinds
                )
            }
        }

        if let ownership = repositories.ownership {
            do {
                for row in try await ownership.ownerships() {
                    let known = row.updatedAt.flatMap { $0 > Date(timeIntervalSince1970: 0) ? $0 : nil }
                    let envelope = try SyncEnvelopeMapper.envelope(
                        ownership: row, updatedAt: known ?? .distantPast
                    )
                    records.append(LocalRecord(
                        kind: .ownership, recordID: envelope.recordID,
                        entityUpdatedAt: known, payload: envelope.payload
                    ))
                }
            } catch {
                try noteCollectFailure(
                    kind: .ownership, error: error, suspectKinds: suspectKinds,
                    excludedKinds: &excludedKinds, failedSuspectKinds: &failedSuspectKinds
                )
            }
        }

        if let profile = repositories.profile {
            do {
                let envelope = try SyncEnvelopeMapper.envelope(
                    profile: profile.load(), updatedAt: .distantPast
                )
                records.append(LocalRecord(
                    kind: .profile, recordID: envelope.recordID,
                    entityUpdatedAt: nil, payload: envelope.payload
                ))
            } catch {
                try noteCollectFailure(
                    kind: .profile, error: error, suspectKinds: suspectKinds,
                    excludedKinds: &excludedKinds, failedSuspectKinds: &failedSuspectKinds
                )
            }
        }

        // Partial collects of a failed kind and local counterparts of
        // protected (invalid remote) records never enter the merge.
        let usableRecords = records.filter {
            !excludedKinds.contains($0.kind) && !protectedIDs.contains($0.id)
        }
        var envelopes = usableRecords.map { record in
            SyncRecordEnvelope(
                kind: record.kind, recordID: record.recordID,
                updatedAt: effectiveUpdatedAt(for: record, now: now),
                payload: record.payload
            )
        }

        // Deletions: synced before, absent now, the kind's repository
        // is available and trusted, and the record is not protected.
        // A suspect kind's absent live entries are protected instead:
        // absence after a repository failure is not evidence of a
        // user deletion. Already-tombstoned entries keep propagating.
        let presentIDs = Set(usableRecords.map(\.id))
        for (id, entry) in state.entries where !presentIDs.contains(id) {
            guard let kind = Self.kind(ofEntryID: id),
                  !unavailableKinds.contains(kind),
                  !excludedKinds.contains(kind),
                  !protectedIDs.contains(id) else {
                continue
            }
            if suspectKinds.contains(kind), entry.deletedAt == nil {
                continue
            }
            let recordID = String(id.dropFirst(kind.rawValue.count + 1))
            if entry.deletedAt != nil {
                envelopes.append(SyncRecordEnvelope(
                    kind: kind, recordID: recordID, updatedAt: min(entry.updatedAt, now),
                    deletedAt: min(entry.deletedAt ?? now, now), payload: Data()
                ))
            } else {
                envelopes.append(SyncRecordEnvelope(
                    kind: kind, recordID: recordID, updatedAt: now,
                    deletedAt: now, payload: Data()
                ))
            }
        }
        return Collected(
            envelopes: envelopes,
            excludedKinds: excludedKinds,
            failedSuspectKinds: failedSuspectKinds
        )
    }

    /// A first repository failure aborts the pass (the caller marks
    /// the kind suspect and persists that). A suspect kind failing
    /// again is merely excluded from this pass, so one permanently
    /// broken archive cannot block every other kind forever.
    private func noteCollectFailure(
        kind: SyncRecordKind,
        error: Error,
        suspectKinds: Set<SyncRecordKind>,
        excludedKinds: inout Set<SyncRecordKind>,
        failedSuspectKinds: inout Set<SyncRecordKind>
    ) throws {
        guard suspectKinds.contains(kind) else {
            throw RepositoryFailure(kind: kind, underlying: error)
        }
        logger?.warning(
            "iCloud sync excluding suspect \(kind.rawValue) kind, repository failed again: \(error)"
        )
        excludedKinds.insert(kind)
        failedSuspectKinds.insert(kind)
    }

    private func effectiveUpdatedAt(for record: LocalRecord, now: Date) -> Date {
        let hash = SyncEnvelopeMapper.payloadHash(record.payload)
        let resolved: Date
        if let entry = state.entries[record.id], entry.deletedAt == nil {
            if entry.payloadHash == hash {
                resolved = max(entry.updatedAt, record.entityUpdatedAt ?? entry.updatedAt)
            } else {
                // Edited since the last sync: the edit happened after
                // it, so `now` is the honest stamp unless the entity
                // claims a later one.
                resolved = max(now, record.entityUpdatedAt ?? now)
            }
        } else if state.entries[record.id] != nil {
            // Resurrected after a tombstone.
            resolved = max(now, record.entityUpdatedAt ?? now)
        } else {
            // Never synced: real entity timestamp if there is one,
            // unknown age otherwise.
            resolved = record.entityUpdatedAt ?? .distantPast
        }
        // Clamp future stamps (skewed clock, poisoned state entry):
        // they must not win every future conflict. The unknown-age
        // sentinel passes through untouched.
        return resolved == .distantPast ? resolved : min(resolved, now)
    }

    private var unavailableKinds: Set<SyncRecordKind> {
        var kinds: Set<SyncRecordKind> = []
        if repositories.deck == nil {
            kinds.formUnion([.deck, .deckNote, .matchupAssessment])
        }
        if repositories.deckNote == nil { kinds.insert(.deckNote) }
        if repositories.match == nil { kinds.insert(.match) }
        if repositories.matchup == nil { kinds.insert(.matchupAssessment) }
        if repositories.variant == nil { kinds.insert(.deckVariant) }
        if repositories.ownership == nil { kinds.insert(.ownership) }
        if repositories.profile == nil { kinds.insert(.profile) }
        return kinds
    }

    // MARK: - Apply remote winners

    private struct ApplyOutcome {
        var skippedIDs: Set<String> = []
        /// Notes isolated at apply time because their deck is gone;
        /// like pre-merge orphans their state entry is dropped, so
        /// no tombstone is ever generated for them.
        var orphanIDs: Set<String> = []
        var failedSuspectKinds: Set<SyncRecordKind> = []
    }

    /// Applies merged winners locally. Decode failures are isolated
    /// per record (validation should already have caught them; this
    /// is the second line of defence). A batch write failure aborts
    /// the pass for a trusted kind — state is not advanced, so the
    /// retry re-merges idempotently — and merely excludes a suspect
    /// kind. Upserts run in dependency order (decks before
    /// notes/assessments, non-current variants before the current
    /// one), tombstones last with children before decks; each kind
    /// applies as one batch instead of one save per envelope.
    private func apply(
        _ envelopes: [SyncRecordEnvelope], expectedLocal: [String: SyncRecordEnvelope],
        generation passGeneration: UInt64,
        suspectKinds: Set<SyncRecordKind>
    ) async throws -> ApplyOutcome {
        var outcome = ApplyOutcome()
        let upserts = envelopes.filter { !$0.isTombstone }
        let tombstones = envelopes.filter(\.isTombstone)

        if let deckRepository = repositories.deck {
            let batch = decodeBatch(upserts, kind: .deck, outcome: &outcome)
            let entities = batch.entities.compactMap { entity -> Deck? in
                if case .deck(let deck) = entity { return deck }
                return nil
            }
            try checkGeneration(passGeneration)
            do {
                if let repository = deckRepository as? FileDeckRepository {
                    try await repository.applyCloudDecks(upserts: entities, deletes: [], expected: expectedLocal)
                } else { try await deckRepository.saveAll(entities) }
            } catch {
                try noteApplyFailure(
                    kind: .deck, ids: batch.ids, error: error,
                    suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let variant = repositories.variant {
            let batch = decodeBatch(upserts, kind: .deckVariant, outcome: &outcome)
            let entities = batch.entities.compactMap { entity -> DeckVariant? in
                if case .deckVariant(let variant) = entity { return variant }
                return nil
            }
            let sorted = entities.sorted { !$0.isCurrent && $1.isCurrent }
            try checkGeneration(passGeneration)
            do {
                try await variant.saveAll(sorted)
            } catch {
                try noteApplyFailure(
                    kind: .deckVariant, ids: batch.ids, error: error,
                    suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let deckNote = repositories.deckNote {
            let batch = decodeBatch(upserts, kind: .deckNote, outcome: &outcome)
            let entities = batch.entities.compactMap { entity -> DeckNote? in
                if case .deckNote(let note) = entity { return note }
                return nil
            }
            try checkGeneration(passGeneration)
            do {
                try await deckNote.saveAll(entities)
            } catch FileDeckRepositoryError.deckNotFound {
                // Orphan notes are filtered before apply; if one
                // still slips through (deck deleted between merge
                // and apply), isolate it instead of failing the
                // whole batch and every other kind with it.
                for (id, note) in zip(batch.ids, entities) {
                    try checkGeneration(passGeneration)
                    do {
                        try await deckNote.save(note)
                    } catch FileDeckRepositoryError.deckNotFound {
                        outcome.orphanIDs.insert(id)
                        logger?.warning("iCloud sync skipping orphan deck note \(id)")
                    } catch {
                        try noteApplyFailure(
                            kind: .deckNote, ids: batch.ids, error: error,
                            suspectKinds: suspectKinds, outcome: &outcome
                        )
                        break
                    }
                }
            } catch {
                try noteApplyFailure(
                    kind: .deckNote, ids: batch.ids, error: error,
                    suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let match = repositories.match {
            let batch = decodeBatch(upserts, kind: .match, outcome: &outcome)
            let entities = batch.entities.compactMap { entity -> MatchRecord? in
                if case .match(let match) = entity { return match }
                return nil
            }
            try checkGeneration(passGeneration)
            do {
                try await match.saveAll(entities)
            } catch {
                try noteApplyFailure(
                    kind: .match, ids: batch.ids, error: error,
                    suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let matchup = repositories.matchup {
            let batch = decodeBatch(upserts, kind: .matchupAssessment, outcome: &outcome)
            let entities = batch.entities.compactMap { entity -> MatchupEntry? in
                if case .matchupAssessment(let entry) = entity { return entry }
                return nil
            }
            try checkGeneration(passGeneration)
            do {
                try await matchup.saveAll(entities)
            } catch {
                try noteApplyFailure(
                    kind: .matchupAssessment, ids: batch.ids, error: error,
                    suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let ownership = repositories.ownership {
            let batch = decodeBatch(upserts, kind: .ownership, outcome: &outcome)
            let entities = batch.entities.compactMap { entity -> CardOwnership? in
                if case .ownership(let ownership) = entity { return ownership }
                return nil
            }
            try checkGeneration(passGeneration)
            do {
                if let repository = ownership as? GRDBCardOwnershipRepository {
                    try await repository.applyCloudOwnership(upserts: entities, deletes: [], expected: expectedLocal)
                } else { try await ownership.saveAll(entities) }
            } catch {
                try noteApplyFailure(
                    kind: .ownership, ids: batch.ids, error: error,
                    suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let profile = repositories.profile {
            let batch = decodeBatch(upserts, kind: .profile, outcome: &outcome)
            try checkGeneration(passGeneration)
            for entity in batch.entities {
                if case .profile(let profileEntity) = entity {
                    profile.save(profileEntity)
                }
            }
        }

        // Tombstones last, children before decks, batched per kind.
        // A profile tombstone is ignored: a profile always exists
        // locally and is never deleted.
        if let matchup = repositories.matchup {
            let ids = tombstoneIDs(in: tombstones, kind: .matchupAssessment)
            try checkGeneration(passGeneration)
            do {
                try await matchup.deleteEntries(ids: ids)
            } catch {
                try noteApplyFailure(
                    kind: .matchupAssessment,
                    ids: tombstoneEnvelopeIDs(in: tombstones, kind: .matchupAssessment),
                    error: error, suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let match = repositories.match {
            let ids = tombstoneIDs(in: tombstones, kind: .match)
            try checkGeneration(passGeneration)
            do {
                try await match.deleteAll(ids: ids)
            } catch {
                try noteApplyFailure(
                    kind: .match,
                    ids: tombstoneEnvelopeIDs(in: tombstones, kind: .match),
                    error: error, suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let deckNote = repositories.deckNote {
            let ids = tombstoneIDs(in: tombstones, kind: .deckNote)
            try checkGeneration(passGeneration)
            do {
                try await deckNote.deleteAll(for: ids)
            } catch {
                try noteApplyFailure(
                    kind: .deckNote,
                    ids: tombstoneEnvelopeIDs(in: tombstones, kind: .deckNote),
                    error: error, suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let variant = repositories.variant {
            let ids = tombstoneIDs(in: tombstones, kind: .deckVariant)
            try checkGeneration(passGeneration)
            do {
                try await variant.deleteVariants(ids: ids)
            } catch {
                try noteApplyFailure(
                    kind: .deckVariant,
                    ids: tombstoneEnvelopeIDs(in: tombstones, kind: .deckVariant),
                    error: error, suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let ownership = repositories.ownership {
            let batch = tombstones.filter { $0.kind == .ownership }
            try checkGeneration(passGeneration)
            do {
                if let repository = ownership as? GRDBCardOwnershipRepository {
                    try await repository.applyCloudOwnership(upserts: [], deletes: batch.map(\.recordID), expected: expectedLocal)
                } else { try await ownership.deleteOwnerships(for: batch.map(\.recordID)) }
            } catch {
                try noteApplyFailure(
                    kind: .ownership, ids: batch.map(\.id), error: error,
                    suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        if let deckRepository = repositories.deck {
            let ids = tombstoneIDs(in: tombstones, kind: .deck)
            try checkGeneration(passGeneration)
            do {
                if let repository = deckRepository as? FileDeckRepository {
                    try await repository.applyCloudDecks(upserts: [], deletes: ids, expected: expectedLocal)
                } else { try await deckRepository.deleteAll(ids: ids) }
            } catch {
                try noteApplyFailure(
                    kind: .deck,
                    ids: tombstoneEnvelopeIDs(in: tombstones, kind: .deck),
                    error: error, suspectKinds: suspectKinds, outcome: &outcome
                )
            }
        }
        return outcome
    }

    /// One decoded upsert entity, typed per kind so batch decoding
    /// needs no closure-parameterised logic.
    private enum DecodedEntity {
        case deck(Deck)
        case deckVariant(DeckVariant)
        case deckNote(DeckNote)
        case match(MatchRecord)
        case matchupAssessment(MatchupEntry)
        case ownership(CardOwnership)
        case profile(UserProfile)
    }

    private struct DecodedBatch {
        let ids: [String]
        let entities: [DecodedEntity]
    }

    /// Decodes one kind's upserts record by record: a payload that
    /// fails to decode is skipped and reported, never allowed to
    /// abort the batch or the sync.
    private func decodeBatch(
        _ upserts: [SyncRecordEnvelope],
        kind: SyncRecordKind,
        outcome: inout ApplyOutcome
    ) -> DecodedBatch {
        var ids: [String] = []
        var entities: [DecodedEntity] = []
        for envelope in upserts where envelope.kind == kind {
            do {
                switch kind {
                case .deck:
                    entities.append(.deck(try SyncEnvelopeMapper.deck(from: envelope)))
                case .deckVariant:
                    entities.append(.deckVariant(try SyncEnvelopeMapper.variant(from: envelope)))
                case .deckNote:
                    entities.append(.deckNote(try SyncEnvelopeMapper.note(from: envelope)))
                case .match:
                    entities.append(.match(try SyncEnvelopeMapper.match(from: envelope)))
                case .matchupAssessment:
                    entities.append(.matchupAssessment(try SyncEnvelopeMapper.assessment(from: envelope)))
                case .ownership:
                    entities.append(.ownership(try SyncEnvelopeMapper.ownership(from: envelope)))
                case .profile:
                    entities.append(.profile(try SyncEnvelopeMapper.profile(from: envelope)))
                }
                ids.append(envelope.id)
            } catch {
                outcome.skippedIDs.insert(envelope.id)
                logger?.warning(
                    "iCloud sync skipping undecodable \(kind.rawValue) record \(envelope.recordID): \(error)"
                )
            }
        }
        return DecodedBatch(ids: ids, entities: entities)
    }

    private func noteApplyFailure(
        kind: SyncRecordKind,
        ids: [String],
        error: Error,
        suspectKinds: Set<SyncRecordKind>,
        outcome: inout ApplyOutcome
    ) throws {
        guard suspectKinds.contains(kind) else {
            throw RepositoryFailure(kind: kind, underlying: error)
        }
        logger?.warning(
            "iCloud sync excluding suspect \(kind.rawValue) kind, apply failed again: \(error)"
        )
        outcome.failedSuspectKinds.insert(kind)
        outcome.skippedIDs.formUnion(ids)
    }

    /// UUID record IDs of one tombstone kind; non-UUID IDs were
    /// already rejected by validation and are skipped here too.
    private func tombstoneIDs(in tombstones: [SyncRecordEnvelope], kind: SyncRecordKind) -> [UUID] {
        tombstones.filter { $0.kind == kind }.compactMap { UUID(uuidString: $0.recordID) }
    }

    private func tombstoneEnvelopeIDs(
        in tombstones: [SyncRecordEnvelope], kind: SyncRecordKind
    ) -> [String] {
        tombstones.filter { $0.kind == kind }.map(\.id)
    }

    // MARK: - Generation and suspect bookkeeping

    private struct SyncInterrupted: Error {}

    private struct RepositoryFailure: Error {
        let kind: SyncRecordKind
        let underlying: Error
    }

    private func checkGeneration(_ passGeneration: UInt64) throws {
        guard passGeneration == generation, state.isEnabled else {
            throw SyncInterrupted()
        }
    }

    /// Kinds to mark suspect when one kind's repository fails. Deck
    /// notes live in the deck archive and assessments are collected
    /// per deck, so a deck failure taints both dependents.
    private static func suspectKinds(for kind: SyncRecordKind) -> Set<SyncRecordKind> {
        kind == .deck ? [.deck, .deckNote, .matchupAssessment] : [kind]
    }

    private func markSuspect(kinds: Set<SyncRecordKind>) {
        let updated = Set(state.suspectKinds ?? []).union(kinds)
        state.suspectKinds = updated.sorted { $0.rawValue < $1.rawValue }
        do {
            try stateStore.save(state)
        } catch {
            // The in-memory mark still protects this process; the
            // failure is logged and the sync already reports failed.
            logger?.error("iCloud sync suspect-kind mark could not be persisted: \(error)")
        }
    }

    private static func kind(ofEntryID id: String) -> SyncRecordKind? {
        SyncRecordKind(rawValue: String(id.split(separator: ":", maxSplits: 1).first ?? ""))
    }
}
