import Foundation
import PokeTrainerLabDomain

/// Repositories the sync engine reads and writes. Optional members mean the
/// archive is unavailable on this device (e.g. competition file failed to
/// open): those kinds are skipped, never invented or deleted remotely.
public struct UserDataSyncRepositories: Sendable {
    public let deck: DeckRepository
    public let deckNote: DeckNoteRepository?
    public let ownership: CardOwnershipRepository
    public let match: MatchRecordRepository?
    public let matchup: MatchupMatrixRepository?
    public let variant: DeckVariantRepository?
    public let profile: (any UserProfileRepository)?

    public init(
        deck: DeckRepository,
        deckNote: DeckNoteRepository?,
        ownership: CardOwnershipRepository,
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
/// One sync: pull every remote envelope, collect local envelopes, merge with
/// `SyncConflictResolver` (the only merge rule), apply remote winners
/// locally, push local winners that differ from remote, then persist the
/// last-synced state. Nothing runs — and the provider is never touched —
/// until `setEnabled(true)` succeeds.
///
/// Effective timestamps: ownership uses its real `updated_at`; note and
/// matchup use their entity `updatedAt`; match uses `playedAt` and variant
/// `createdAt`/`archivedAt` as a floor. An edit since the last sync (payload
/// hash changed) stamps `now`. Records of unknown age (deck, profile,
/// ownership migrated from schema v1) lose against any remote record and
/// are stamped `now` only when the cloud has no counterpart, so enabling
/// sync on a second device cannot overwrite real edits with stale data.
public actor UserDataSyncEngineImpl: UserDataSyncEngine {
    private let provider: UserDataSyncProvider
    private let repositories: UserDataSyncRepositories
    private let stateStore: UserDataSyncStateStore
    private let clock: UserDataSyncClock
    private let logger: AppLogger?
    private let resolver = SyncConflictResolver()

    private var state: UserDataSyncState
    private var currentStatus: UserDataSyncStatus
    private var isSyncing = false

    public init(
        provider: UserDataSyncProvider,
        repositories: UserDataSyncRepositories,
        stateStore: UserDataSyncStateStore,
        clock: UserDataSyncClock = SystemUserDataSyncClock(),
        logger: AppLogger? = nil
    ) {
        self.provider = provider
        self.repositories = repositories
        self.stateStore = stateStore
        self.clock = clock
        self.logger = logger
        state = stateStore.load()
        currentStatus = state.isEnabled ? .idle(lastSyncAt: state.lastSyncAt) : .off
    }

    public func status() async -> UserDataSyncStatus {
        currentStatus
    }

    public func setEnabled(_ enabled: Bool) async -> UserDataSyncStatus {
        guard enabled else {
            state.isEnabled = false
            stateStore.save(state)
            currentStatus = .off
            return currentStatus
        }
        switch await provider.availability() {
        case .available:
            state.isEnabled = true
            stateStore.save(state)
            return await syncNow()
        case .unavailable(let reason):
            // Stay off: the toggle must not claim sync the device cannot do.
            state.isEnabled = false
            stateStore.save(state)
            currentStatus = .unavailable(reason: reason)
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
        currentStatus = .syncing
        defer { isSyncing = false }

        switch await provider.availability() {
        case .available:
            break
        case .unavailable(let reason):
            currentStatus = .unavailable(reason: reason)
            return currentStatus
        }

        do {
            try await performSync()
            currentStatus = .idle(lastSyncAt: state.lastSyncAt)
        } catch {
            logger?.error("iCloud sync failed: \(error)")
            currentStatus = .failed(message: error.localizedDescription)
        }
        return currentStatus
    }

    // MARK: - Sync pass

    private func performSync() async throws {
        let now = clock.now()
        let remote = try await provider.pull(since: nil)
        let remoteByID = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let local = try await collectLocal(now: now)
        let localByID = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var merged = resolver.merge(local: local, remote: remote)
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

        let toApply = merged.filter { localByID[$0.id] != $0 }
        try await apply(toApply)

        let toPush = merged.filter { remoteByID[$0.id] != $0 }
        try await provider.push(toPush)

        state.entries = Dictionary(uniqueKeysWithValues: merged.map { envelope in
            (envelope.id, UserDataSyncState.Entry(
                updatedAt: envelope.updatedAt,
                payloadHash: SyncEnvelopeMapper.payloadHash(envelope.payload),
                deletedAt: envelope.deletedAt
            ))
        })
        state.lastSyncAt = now
        stateStore.save(state)
        logger?.info("iCloud sync done: applied \(toApply.count), pushed \(toPush.count)")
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

    private func collectLocal(now: Date) async throws -> [SyncRecordEnvelope] {
        var records: [LocalRecord] = []

        let decks = try await repositories.deck.decks()
        for deck in decks {
            let envelope = try SyncEnvelopeMapper.envelope(deck: deck, updatedAt: .distantPast)
            records.append(LocalRecord(
                kind: .deck, recordID: envelope.recordID,
                entityUpdatedAt: nil, payload: envelope.payload
            ))
            if let deckNote = repositories.deckNote,
               let note = try await deckNote.note(for: deck.id) {
                let noteEnvelope = try SyncEnvelopeMapper.envelope(note: note, updatedAt: note.updatedAt)
                records.append(LocalRecord(
                    kind: .deckNote, recordID: noteEnvelope.recordID,
                    entityUpdatedAt: note.updatedAt, payload: noteEnvelope.payload
                ))
            }
            if let matchup = repositories.matchup {
                for entry in try await matchup.entries(deckID: deck.id) {
                    let entryEnvelope = try SyncEnvelopeMapper.envelope(
                        assessment: entry, updatedAt: entry.updatedAt
                    )
                    records.append(LocalRecord(
                        kind: .matchupAssessment, recordID: entryEnvelope.recordID,
                        entityUpdatedAt: entry.updatedAt, payload: entryEnvelope.payload
                    ))
                }
            }
        }

        if let variant = repositories.variant {
            for deckVariant in try await variant.allVariants() {
                let floor = max(deckVariant.createdAt, deckVariant.archivedAt ?? deckVariant.createdAt)
                let envelope = try SyncEnvelopeMapper.envelope(variant: deckVariant, updatedAt: floor)
                records.append(LocalRecord(
                    kind: .deckVariant, recordID: envelope.recordID,
                    entityUpdatedAt: floor, payload: envelope.payload
                ))
            }
        }

        if let match = repositories.match {
            for matchRecord in try await match.matches() {
                let envelope = try SyncEnvelopeMapper.envelope(
                    match: matchRecord, updatedAt: matchRecord.playedAt
                )
                records.append(LocalRecord(
                    kind: .match, recordID: envelope.recordID,
                    entityUpdatedAt: matchRecord.playedAt, payload: envelope.payload
                ))
            }
        }

        for ownership in try await repositories.ownership.ownerships() {
            let known = ownership.updatedAt.flatMap { $0 > Date(timeIntervalSince1970: 0) ? $0 : nil }
            let envelope = try SyncEnvelopeMapper.envelope(
                ownership: ownership, updatedAt: known ?? .distantPast
            )
            records.append(LocalRecord(
                kind: .ownership, recordID: envelope.recordID,
                entityUpdatedAt: known, payload: envelope.payload
            ))
        }

        if let profile = repositories.profile {
            let envelope = try SyncEnvelopeMapper.envelope(
                profile: profile.load(), updatedAt: .distantPast
            )
            records.append(LocalRecord(
                kind: .profile, recordID: envelope.recordID,
                entityUpdatedAt: nil, payload: envelope.payload
            ))
        }

        var envelopes = records.map { record in
            SyncRecordEnvelope(
                kind: record.kind, recordID: record.recordID,
                updatedAt: effectiveUpdatedAt(for: record, now: now),
                payload: record.payload
            )
        }

        // Deletions: synced before, absent now, and the kind's repository is
        // available (a missing archive must not tombstone the cloud copy).
        let presentIDs = Set(records.map(\.id))
        for (id, entry) in state.entries where !presentIDs.contains(id) {
            guard let kind = SyncRecordKind(rawValue: String(id.split(separator: ":", maxSplits: 1).first ?? "")),
                  isKindAvailable(kind) else {
                continue
            }
            let recordID = String(id.dropFirst(kind.rawValue.count + 1))
            if entry.deletedAt != nil {
                envelopes.append(SyncRecordEnvelope(
                    kind: kind, recordID: recordID, updatedAt: entry.updatedAt,
                    deletedAt: entry.deletedAt, payload: Data()
                ))
            } else {
                envelopes.append(SyncRecordEnvelope(
                    kind: kind, recordID: recordID, updatedAt: now,
                    deletedAt: now, payload: Data()
                ))
            }
        }
        return envelopes
    }

    private func effectiveUpdatedAt(for record: LocalRecord, now: Date) -> Date {
        let hash = SyncEnvelopeMapper.payloadHash(record.payload)
        guard let entry = state.entries[record.id], entry.deletedAt == nil else {
            // Never synced (or resurrected after a tombstone): real entity
            // timestamp if there is one, unknown age otherwise.
            if state.entries[record.id] != nil {
                return max(now, record.entityUpdatedAt ?? now)
            }
            return record.entityUpdatedAt ?? .distantPast
        }
        if entry.payloadHash == hash {
            return max(entry.updatedAt, record.entityUpdatedAt ?? entry.updatedAt)
        }
        // Edited since the last sync: the edit happened after it, so `now`
        // is the honest stamp unless the entity claims a later one.
        return max(now, record.entityUpdatedAt ?? now)
    }

    private func isKindAvailable(_ kind: SyncRecordKind) -> Bool {
        switch kind {
        case .deck, .ownership:
            return true
        case .deckNote:
            return repositories.deckNote != nil
        case .match:
            return repositories.match != nil
        case .matchupAssessment:
            return repositories.matchup != nil
        case .deckVariant:
            return repositories.variant != nil
        case .profile:
            return repositories.profile != nil
        }
    }

    // MARK: - Apply remote winners

    private func apply(_ envelopes: [SyncRecordEnvelope]) async throws {
        let upserts = envelopes.filter { !$0.isTombstone }
        let tombstones = envelopes.filter(\.isTombstone)

        try await applyUpserts(upserts)
        try await applyTombstones(tombstones)
    }

    private func applyUpserts(_ upserts: [SyncRecordEnvelope]) async throws {
        // Upserts in dependency order: decks before notes/assessments,
        // non-current variants before the current one (saving a current
        // variant demotes the others for that deck).
        for envelope in upserts where envelope.kind == .deck {
            try await repositories.deck.save(SyncEnvelopeMapper.deck(from: envelope))
        }
        if let variant = repositories.variant {
            let variants = try upserts.filter { $0.kind == .deckVariant }
                .map(SyncEnvelopeMapper.variant(from:))
                .sorted { !$0.isCurrent && $1.isCurrent }
            for deckVariant in variants {
                try await variant.save(deckVariant)
            }
        }
        if let deckNote = repositories.deckNote {
            for envelope in upserts where envelope.kind == .deckNote {
                try await deckNote.save(SyncEnvelopeMapper.note(from: envelope))
            }
        }
        if let match = repositories.match {
            for envelope in upserts where envelope.kind == .match {
                try await match.save(SyncEnvelopeMapper.match(from: envelope))
            }
        }
        if let matchup = repositories.matchup {
            for envelope in upserts where envelope.kind == .matchupAssessment {
                try await matchup.save(SyncEnvelopeMapper.assessment(from: envelope))
            }
        }
        for envelope in upserts where envelope.kind == .ownership {
            try await repositories.ownership.save(SyncEnvelopeMapper.ownership(from: envelope))
        }
        if let profile = repositories.profile {
            for envelope in upserts where envelope.kind == .profile {
                profile.save(try SyncEnvelopeMapper.profile(from: envelope))
            }
        }
    }

    private func applyTombstones(_ tombstones: [SyncRecordEnvelope]) async throws {
        // Tombstones last, children before decks. A profile tombstone is
        // ignored: a profile always exists locally and is never deleted.
        if let matchup = repositories.matchup {
            for envelope in tombstones where envelope.kind == .matchupAssessment {
                if let id = UUID(uuidString: envelope.recordID) {
                    try await matchup.deleteEntry(id: id)
                }
            }
        }
        if let match = repositories.match {
            for envelope in tombstones where envelope.kind == .match {
                if let id = UUID(uuidString: envelope.recordID) {
                    try await match.delete(id: id)
                }
            }
        }
        if let deckNote = repositories.deckNote {
            for envelope in tombstones where envelope.kind == .deckNote {
                if let id = UUID(uuidString: envelope.recordID) {
                    try await deckNote.delete(for: id)
                }
            }
        }
        if let variant = repositories.variant {
            for envelope in tombstones where envelope.kind == .deckVariant {
                if let id = UUID(uuidString: envelope.recordID) {
                    try await variant.deleteVariant(id: id)
                }
            }
        }
        for envelope in tombstones where envelope.kind == .ownership {
            try await repositories.ownership.deleteOwnership(for: envelope.recordID)
        }
        for envelope in tombstones where envelope.kind == .deck {
            if let id = UUID(uuidString: envelope.recordID) {
                try await repositories.deck.delete(id: id)
            }
        }
    }
}
