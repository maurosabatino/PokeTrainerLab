import CloudKit
import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class UserDataSyncEngineTests: XCTestCase {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeEngine(
        provider: FakeSyncProvider,
        decks: FakeDeckRepository?,
        ownership: FakeOwnershipRepository?,
        profile: FakeProfileRepository = FakeProfileRepository(),
        deckNote: FakeDeckNoteRepository? = nil,
        stateStore: InMemorySyncStateStore = InMemorySyncStateStore()
    ) -> UserDataSyncEngineImpl {
        UserDataSyncEngineImpl(
            provider: provider,
            repositories: UserDataSyncRepositories(
                deck: decks, deckNote: deckNote, ownership: ownership,
                match: nil, matchup: nil, variant: nil, profile: profile
            ),
            stateStore: stateStore,
            clock: FixedSyncClock(date: fixedNow)
        )
    }

    func test_syncIsOffByDefault_andProviderUntouched() async {
        let provider = FakeSyncProvider()
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(), ownership: FakeOwnershipRepository()
        )
        let status = await engine.syncNow()
        XCTAssertEqual(status, .off)
        let pulls = await provider.pullCount
        let pushes = await provider.pushCount
        XCTAssertEqual(pulls, 0)
        XCTAssertEqual(pushes, 0)
    }

    func test_enableWhenUnavailable_staysOffWithReason() async {
        let provider = FakeSyncProvider(availability: .unavailable(reason: .noAccount))
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(), ownership: FakeOwnershipRepository()
        )
        let status = await engine.setEnabled(true)
        XCTAssertEqual(status, .unavailable(reason: .noAccount))
        let pushes = await provider.pushCount
        XCTAssertEqual(pushes, 0)
    }

    func test_enablePushesLocalRecords_secondSyncPushesNothing() async throws {
        let provider = FakeSyncProvider()
        let deck = Deck(name: "Charizard")
        let decks = FakeDeckRepository(initial: [deck])
        let ownership = FakeOwnershipRepository(initial: [
            CardOwnership(
                variantID: "sv10-001_en-US", copiesCount: 3,
                updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
        ])
        let engine = makeEngine(provider: provider, decks: decks, ownership: ownership)

        let status = await engine.setEnabled(true)
        XCTAssertEqual(status, .idle(lastSyncAt: fixedNow))
        var remote = await provider.records
        XCTAssertEqual(Set(remote.map(\.kind)), [.deck, .ownership, .profile])
        // Unknown-age deck is stamped at first sync, ownership keeps its own.
        XCTAssertEqual(remote.first { $0.kind == .deck }?.updatedAt, fixedNow)
        XCTAssertEqual(
            remote.first { $0.kind == .ownership }?.updatedAt,
            Date(timeIntervalSince1970: 1_700_000_000)
        )

        _ = await engine.syncNow()
        remote = await provider.records
        let pushedBatches = await provider.pushedBatches
        XCTAssertEqual(pushedBatches.count, 1, "unchanged records must not be re-pushed")
        XCTAssertEqual(remote.count, 3)
    }

    func test_remoteNewerOwnershipWins_unknownAgeDeckLoses() async throws {
        let deckID = UUID()
        let remoteDeck = Deck(id: deckID, name: "Remote name")
        let provider = FakeSyncProvider(initial: [
            try SyncEnvelopeMapper.envelope(
                deck: remoteDeck, updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            try SyncEnvelopeMapper.envelope(
                ownership: CardOwnership(variantID: "sv10-001_en-US", copiesCount: 4),
                updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
        ])
        let decks = FakeDeckRepository(initial: [Deck(id: deckID, name: "Local stale name")])
        let ownership = FakeOwnershipRepository(initial: [
            CardOwnership(variantID: "sv10-001_en-US", copiesCount: 1, updatedAt: Date(timeIntervalSince1970: 0))
        ])
        let engine = makeEngine(provider: provider, decks: decks, ownership: ownership)

        _ = await engine.setEnabled(true)

        let appliedDecks = try await decks.decks()
        XCTAssertEqual(appliedDecks.first?.name, "Remote name")
        let appliedOwnership = try await ownership.ownership(for: "sv10-001_en-US")
        XCTAssertEqual(appliedOwnership?.copiesCount, 4)
        XCTAssertEqual(appliedOwnership?.updatedAt, Date(timeIntervalSince1970: 1_700_000_000))
    }

    func test_localDeletionPropagatesAsTombstone() async throws {
        let provider = FakeSyncProvider()
        let deck = Deck(name: "To delete")
        let decks = FakeDeckRepository(initial: [deck])
        let engine = makeEngine(provider: provider, decks: decks, ownership: FakeOwnershipRepository())
        _ = await engine.setEnabled(true)

        try await decks.delete(id: deck.id)
        _ = await engine.syncNow()

        let remote = await provider.records
        let tombstone = remote.first { $0.kind == .deck }
        XCTAssertEqual(tombstone?.isTombstone, true)
        XCTAssertEqual(tombstone?.deletedAt, fixedNow)
    }

    func test_envelopeMapperRoundTrip_andCloudKitRecordMapping() throws {
        let ownership = CardOwnership(variantID: "sv10-001_it-IT", copiesCount: 2)
        let stamp = Date(timeIntervalSince1970: 1_700_000_000)
        let envelope = try SyncEnvelopeMapper.envelope(ownership: ownership, updatedAt: stamp)
        let decoded = try SyncEnvelopeMapper.ownership(from: envelope)
        XCTAssertEqual(decoded.variantID, ownership.variantID)
        XCTAssertEqual(decoded.copiesCount, 2)
        XCTAssertEqual(decoded.updatedAt, stamp)

        let zoneID = CKRecordZone.ID(zoneName: CloudKitUserDataSyncProvider.zoneName)
        let record = CloudKitUserDataSyncProvider.record(from: envelope, zoneID: zoneID)
        XCTAssertEqual(CloudKitUserDataSyncProvider.envelope(from: record), envelope)
        // Record names must stay in CloudKit's safe charset.
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        XCTAssertTrue(record.recordID.recordName.unicodeScalars.allSatisfy { allowed.contains($0) })
    }
    // MARK: - Unavailable kinds

    func test_unavailableDeckKind_preservesStateAndRemote_noTombstone() async throws {
        let remoteDeck = Deck(name: "Cloud deck")
        let deckEntry = UserDataSyncState.Entry(
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000), payloadHash: "hash"
        )
        let store = InMemorySyncStateStore(initial: UserDataSyncState(
            entries: ["deck:\(remoteDeck.id.uuidString)": deckEntry]
        ))
        let provider = FakeSyncProvider(initial: [
            try SyncEnvelopeMapper.envelope(
                deck: remoteDeck, updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
        ])
        // Deck repository unavailable (in-memory fallback): ownership
        // still syncs, the deck kind is excluded entirely.
        let ownership = FakeOwnershipRepository(initial: [
            CardOwnership(variantID: "sv10-001_en-US", copiesCount: 2,
                          updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
        ])
        let engine = makeEngine(provider: provider, decks: nil, ownership: ownership, stateStore: store)

        let status = await engine.setEnabled(true)
        XCTAssertEqual(status, .idle(lastSyncAt: fixedNow))
        let remote = await provider.records
        let deckRecord = remote.first { $0.kind == .deck }
        XCTAssertEqual(deckRecord?.isTombstone, false, "unavailable kind must not tombstone the cloud copy")
        XCTAssertTrue(remote.contains { $0.kind == .ownership })
        XCTAssertEqual(
            store.load().entries["deck:\(remoteDeck.id.uuidString)"], deckEntry,
            "unavailable kind state entry must be preserved verbatim"
        )
        let pushedBatches = await provider.pushedBatches
        let pushed = pushedBatches.flatMap { $0 }
        XCTAssertFalse(pushed.contains { $0.kind == .deck })
    }

    func test_unavailableMatchKind_preservesStateAndRemote() async throws {
        let match = MatchRecord(
            deckID: UUID(), opponentArchetype: DeckArchetype(name: "Dragapult"),
            outcome: .win, playedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let matchEntry = UserDataSyncState.Entry(
            updatedAt: match.playedAt, payloadHash: "hash"
        )
        let store = InMemorySyncStateStore(initial: UserDataSyncState(
            entries: ["match:\(match.id.uuidString)": matchEntry]
        ))
        let provider = FakeSyncProvider(initial: [
            try SyncEnvelopeMapper.envelope(match: match, updatedAt: match.playedAt)
        ])
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(),
            ownership: FakeOwnershipRepository(), stateStore: store
        )

        let status = await engine.setEnabled(true)
        XCTAssertEqual(status, .idle(lastSyncAt: fixedNow))
        let remote = await provider.records
        XCTAssertEqual(remote.first { $0.kind == .match }?.isTombstone, false)
        XCTAssertEqual(store.load().entries["match:\(match.id.uuidString)"], matchEntry)
        let pushedBatches = await provider.pushedBatches
        let pushed = pushedBatches.flatMap { $0 }
        XCTAssertFalse(pushed.contains { $0.kind == .match })
    }

    // MARK: - Envelope validation

    func test_invalidRemoteRecord_isolatedNotAppliedNotPushedOver() async throws {
        let deckID = UUID()
        let payloadDeck = Deck(id: deckID, name: "Payload deck")
        let validEnvelope = try SyncEnvelopeMapper.envelope(
            deck: payloadDeck, updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        // Payload id does not match the recordID: corrupt record.
        let invalidDeck = SyncRecordEnvelope(
            kind: .deck, recordID: UUID().uuidString,
            updatedAt: validEnvelope.updatedAt, payload: validEnvelope.payload
        )
        let provider = FakeSyncProvider(initial: [
            invalidDeck,
            try SyncEnvelopeMapper.envelope(
                ownership: CardOwnership(variantID: "sv10-001_en-US", copiesCount: 4),
                updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
        ])
        let decks = FakeDeckRepository(initial: [Deck(id: deckID, name: "Local deck")])
        let ownership = FakeOwnershipRepository()
        let engine = makeEngine(provider: provider, decks: decks, ownership: ownership)

        let status = await engine.setEnabled(true)
        XCTAssertEqual(status, .idle(lastSyncAt: fixedNow), "one invalid record must not block the sync")
        let appliedOwnership = try await ownership.ownership(for: "sv10-001_en-US")
        XCTAssertEqual(appliedOwnership?.copiesCount, 4)
        let localDecks = try await decks.decks()
        XCTAssertEqual(localDecks.first?.name, "Local deck")
        let remote = await provider.records
        XCTAssertTrue(remote.contains(invalidDeck), "invalid record must be left untouched in the cloud")
    }

    func test_invalidQuantity_isolated_otherRecordsStillSync() async throws {
        let remoteDeck = Deck(name: "Remote deck")
        let provider = FakeSyncProvider(initial: [
            try SyncEnvelopeMapper.envelope(
                deck: remoteDeck, updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            SyncRecordEnvelope(
                kind: .ownership, recordID: "sv10-001_en-US",
                updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
                payload: Data(#"{"copiesCount":2000000,"variantID":"sv10-001_en-US"}"#.utf8)
            )
        ])
        let decks = FakeDeckRepository()
        let ownership = FakeOwnershipRepository()
        let engine = makeEngine(provider: provider, decks: decks, ownership: ownership)

        let status = await engine.setEnabled(true)
        XCTAssertEqual(status, .idle(lastSyncAt: fixedNow))
        let appliedDecks = try await decks.decks()
        XCTAssertEqual(appliedDecks.map(\.name), ["Remote deck"])
        let appliedOwnership = try await ownership.ownership(for: "sv10-001_en-US")
        XCTAssertNil(appliedOwnership, "out-of-bounds quantity must not be applied")
    }

    func test_futureTimestamp_clampedToNow() async throws {
        let future = fixedNow.addingTimeInterval(10 * 365 * 24 * 3600)
        let provider = FakeSyncProvider(initial: [
            try SyncEnvelopeMapper.envelope(
                ownership: CardOwnership(variantID: "sv10-001_en-US", copiesCount: 4),
                updatedAt: future
            )
        ])
        let ownership = FakeOwnershipRepository(initial: [
            CardOwnership(variantID: "sv10-001_en-US", copiesCount: 1,
                          updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
        ])
        let store = InMemorySyncStateStore()
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(),
            ownership: ownership, stateStore: store
        )

        _ = await engine.setEnabled(true)
        let applied = try await ownership.ownership(for: "sv10-001_en-US")
        XCTAssertEqual(applied?.copiesCount, 4)
        XCTAssertEqual(applied?.updatedAt, fixedNow, "future stamp must clamp to now")
        XCTAssertEqual(store.load().entries["ownership:sv10-001_en-US"]?.updatedAt, fixedNow)
        let remote = await provider.records
        XCTAssertEqual(
            remote.first { $0.kind == .ownership }?.updatedAt, fixedNow,
            "clamped envelope is pushed back so the cloud copy heals"
        )
    }

    func test_orphanNote_skipped_othersSync_noTombstoneLater() async throws {
        let missingDeckID = UUID()
        let note = DeckNote(
            deckID: missingDeckID, body: "orphan",
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let provider = FakeSyncProvider(initial: [
            try SyncEnvelopeMapper.envelope(note: note, updatedAt: note.updatedAt),
            try SyncEnvelopeMapper.envelope(
                ownership: CardOwnership(variantID: "sv10-001_en-US", copiesCount: 3),
                updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
        ])
        let notes = FakeDeckNoteRepository(existingDeckIDs: [])
        let ownership = FakeOwnershipRepository()
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(),
            ownership: ownership, deckNote: notes
        )

        let status = await engine.setEnabled(true)
        XCTAssertEqual(status, .idle(lastSyncAt: fixedNow), "orphan note must not fail the sync")
        let appliedOwnership = try await ownership.ownership(for: "sv10-001_en-US")
        XCTAssertEqual(appliedOwnership?.copiesCount, 3)
        let appliedNotes = await notes.allNotes()
        XCTAssertTrue(appliedNotes.isEmpty)

        // Second sync: the orphan is skipped again, never tombstoned.
        _ = await engine.syncNow()
        let remote = await provider.records
        XCTAssertEqual(remote.first { $0.kind == .deckNote }?.isTombstone, false)
    }

    // MARK: - Opt-out during sync

    func test_optOutDuringPull_abortsBeforePush() async throws {
        let provider = FakeSyncProvider()
        let gate = AsyncGate()
        await provider.setPullGate(gate)
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(initial: [Deck(name: "Local")]),
            ownership: FakeOwnershipRepository()
        )

        let enabling = Task { await engine.setEnabled(true) }
        await gate.waitUntilEntered()
        let offStatus = await engine.setEnabled(false)
        XCTAssertEqual(offStatus, .off)
        await gate.open()
        let enableStatus = await enabling.value
        XCTAssertEqual(enableStatus, .off)
        let pushes = await provider.pushCount
        XCTAssertEqual(pushes, 0, "opt-out during pull must abort before any push")
        let status = await engine.status()
        XCTAssertEqual(status, .off)
    }

    func test_optOutDuringPush_stateNotAdvanced() async throws {
        let provider = FakeSyncProvider()
        let gate = AsyncGate()
        await provider.setPushGate(gate)
        let store = InMemorySyncStateStore()
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(initial: [Deck(name: "Local")]),
            ownership: FakeOwnershipRepository(), stateStore: store
        )

        let enabling = Task { await engine.setEnabled(true) }
        await gate.waitUntilEntered()
        _ = await engine.setEnabled(false)
        await gate.open()
        let enableStatus = await enabling.value
        XCTAssertEqual(enableStatus, .off)
        // The push already in flight landed, but state must not claim
        // a completed sync under an opt-out.
        XCTAssertFalse(store.load().isEnabled)
        XCTAssertNil(store.load().lastSyncAt)
        XCTAssertTrue(store.load().entries.isEmpty)
    }

    // MARK: - State save failures

    func test_stateSaveFailureDuringSync_propagatedAsFailed_thenRecovers() async {
        let provider = FakeSyncProvider()
        // Save #1 persists the opt-in, save #2 is the post-sync state.
        let store = InMemorySyncStateStore(failingSaveNumbers: [2])
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(initial: [Deck(name: "Local")]),
            ownership: FakeOwnershipRepository(), stateStore: store
        )

        let status = await engine.setEnabled(true)
        guard case .failed = status else {
            return XCTFail("state save failure must surface as failed, got \(status)")
        }
        let retryStatus = await engine.syncNow()
        XCTAssertEqual(retryStatus, .idle(lastSyncAt: fixedNow))
        let pushedBatches = await provider.pushedBatches
        XCTAssertEqual(pushedBatches.count, 1, "retry must not re-push what already landed")
    }

    func test_optInSaveFailure_providerUntouched() async {
        let provider = FakeSyncProvider()
        let store = InMemorySyncStateStore(failingSaveNumbers: [1])
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(),
            ownership: FakeOwnershipRepository(), stateStore: store
        )

        let status = await engine.setEnabled(true)
        guard case .failed = status else {
            return XCTFail("opt-in save failure must surface as failed, got \(status)")
        }
        let pulls = await provider.pullCount
        XCTAssertEqual(pulls, 0)
    }

    // MARK: - Repository failure / suspect kinds

    func test_repositoryFailure_abortsMarksSuspect_nextSyncRepopulatesNoTombstone() async throws {
        let remoteDeck = Deck(name: "Cloud deck")
        let store = InMemorySyncStateStore(initial: UserDataSyncState(entries: [
            "deck:\(remoteDeck.id.uuidString)": UserDataSyncState.Entry(
                updatedAt: Date(timeIntervalSince1970: 1_700_000_000), payloadHash: "hash"
            )
        ]))
        let provider = FakeSyncProvider(initial: [
            try SyncEnvelopeMapper.envelope(
                deck: remoteDeck, updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
        ])
        let decks = FakeDeckRepository()
        await decks.failNextDecks()
        let engine = makeEngine(
            provider: provider, decks: decks,
            ownership: FakeOwnershipRepository(), stateStore: store
        )

        let failedStatus = await engine.setEnabled(true)
        guard case .failed = failedStatus else {
            return XCTFail("repository failure must abort the sync, got \(failedStatus)")
        }
        XCTAssertTrue(store.load().suspectKinds?.contains(.deck) ?? false)
        var pushes = await provider.pushCount
        XCTAssertEqual(pushes, 0)

        // Archive recovered to empty: the suspect kind must not
        // tombstone the cloud deck; instead the cloud copy
        // repopulates the local archive and the suspect mark clears.
        let status = await engine.syncNow()
        XCTAssertEqual(status, .idle(lastSyncAt: fixedNow))
        let localDecks = try await decks.decks()
        XCTAssertEqual(localDecks.map(\.name), ["Cloud deck"])
        let remote = await provider.records
        XCTAssertEqual(remote.first { $0.kind == .deck }?.isTombstone, false)
        let pushedBatches = await provider.pushedBatches
        let pushed = pushedBatches.flatMap { $0 }
        XCTAssertFalse(pushed.contains { $0.kind == .deck && $0.isTombstone })
        XCTAssertFalse(store.load().suspectKinds?.contains(.deck) ?? false)
        pushes = await provider.pushCount
        XCTAssertGreaterThanOrEqual(pushes, 0)
    }

}

// MARK: - Fakes

private struct FixedSyncClock: UserDataSyncClock {
    let date: Date
    func now() -> Date { date }
}

private enum FakeSyncError: Error {
    case repositoryUnavailable
    case stateSaveFailed
}

private final class InMemorySyncStateStore: UserDataSyncStateStore, @unchecked Sendable {
    private let lock = NSLock()
    private var state: UserDataSyncState
    private let failingSaveNumbers: Set<Int>
    private var saveCount = 0

    init(
        initial: UserDataSyncState = UserDataSyncState(),
        failingSaveNumbers: Set<Int> = []
    ) {
        state = initial
        self.failingSaveNumbers = failingSaveNumbers
    }

    func load() -> UserDataSyncState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    func save(_ state: UserDataSyncState) throws {
        lock.lock()
        defer { lock.unlock() }
        saveCount += 1
        if failingSaveNumbers.contains(saveCount) {
            throw FakeSyncError.stateSaveFailed
        }
        self.state = state
    }
}

/// One-way async gate so tests can hold a sync inside pull/push and
/// opt out while it is in flight, deterministically.
private actor AsyncGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var enteredWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []
    private(set) var enteredCount = 0

    func wait() async {
        enteredCount += 1
        let satisfied = enteredWaiters.filter { enteredCount >= $0.count }
        enteredWaiters.removeAll { enteredCount >= $0.count }
        satisfied.forEach { $0.continuation.resume() }
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func waitUntilEntered(_ count: Int = 1) async {
        if enteredCount >= count { return }
        await withCheckedContinuation { enteredWaiters.append((count, $0)) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }
}

private actor FakeSyncProvider: UserDataSyncProvider {
    private let availabilityResult: UserDataSyncAvailability
    private(set) var records: [SyncRecordEnvelope]
    private(set) var pullCount = 0
    private(set) var pushedBatches: [[SyncRecordEnvelope]] = []
    var pullGate: AsyncGate?
    var pushGate: AsyncGate?

    var pushCount: Int { pushedBatches.count }

    init(
        availability: UserDataSyncAvailability = .available,
        initial: [SyncRecordEnvelope] = []
    ) {
        availabilityResult = availability
        records = initial
    }

    func availability() async -> UserDataSyncAvailability { availabilityResult }

    func setPullGate(_ gate: AsyncGate) { pullGate = gate }
    func setPushGate(_ gate: AsyncGate) { pushGate = gate }

    func push(_ newRecords: [SyncRecordEnvelope]) async throws {
        if let pushGate {
            await pushGate.wait()
        }
        guard !newRecords.isEmpty else { return }
        pushedBatches.append(newRecords)
        for record in newRecords {
            records.removeAll { $0.id == record.id }
            records.append(record)
        }
    }

    func pull(since: Date?) async throws -> [SyncRecordEnvelope] {
        pullCount += 1
        if let pullGate {
            await pullGate.wait()
        }
        return records
    }
}

private actor FakeDeckRepository: DeckRepository {
    private var storage: [Deck]
    private var failNextDecksCall = false

    init(initial: [Deck] = []) { storage = initial }

    func failNextDecks() {
        failNextDecksCall = true
    }

    func decks() async throws -> [Deck] {
        if failNextDecksCall {
            failNextDecksCall = false
            throw FakeSyncError.repositoryUnavailable
        }
        return storage
    }
    func deck(id: Deck.ID) async throws -> Deck? { storage.first { $0.id == id } }

    func save(_ deck: Deck) async throws {
        storage.removeAll { $0.id == deck.id }
        storage.append(deck)
    }

    func delete(id: Deck.ID) async throws {
        storage.removeAll { $0.id == id }
    }
}

private actor FakeOwnershipRepository: CardOwnershipRepository {
    private var storage: [CardOwnership]

    init(initial: [CardOwnership] = []) { storage = initial }

    func ownerships() async throws -> [CardOwnership] { storage }
    func ownership(for variantID: String) async throws -> CardOwnership? {
        storage.first { $0.variantID == variantID }
    }

    func save(_ ownership: CardOwnership) async throws {
        storage.removeAll { $0.variantID == ownership.variantID }
        storage.append(ownership)
    }

    func deleteOwnership(for variantID: String) async throws {
        storage.removeAll { $0.variantID == variantID }
    }
}

private final class FakeProfileRepository: UserProfileRepository, @unchecked Sendable {
    private let lock = NSLock()
    private var profile = UserProfile.default

    func load() -> UserProfile {
        lock.lock()
        defer { lock.unlock() }
        return profile
    }

    func save(_ profile: UserProfile) {
        lock.lock()
        self.profile = profile
        lock.unlock()
    }
}


private actor FakeDeckNoteRepository: DeckNoteRepository {
    private var storage: [DeckNote]
    private let existingDeckIDs: Set<UUID>

    init(initial: [DeckNote] = [], existingDeckIDs: Set<UUID> = []) {
        storage = initial
        self.existingDeckIDs = existingDeckIDs
    }

    func allNotes() -> [DeckNote] { storage }

    func note(for deckID: Deck.ID) async throws -> DeckNote? {
        storage.first { $0.deckID == deckID }
    }

    func save(_ note: DeckNote) async throws {
        guard existingDeckIDs.contains(note.deckID) else {
            throw FileDeckRepositoryError.deckNotFound(note.deckID)
        }
        storage.removeAll { $0.deckID == note.deckID }
        storage.append(note)
    }

    func delete(for deckID: Deck.ID) async throws {
        storage.removeAll { $0.deckID == deckID }
    }
}
