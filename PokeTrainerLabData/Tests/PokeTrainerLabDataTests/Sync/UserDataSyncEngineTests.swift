import CloudKit
import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class UserDataSyncEngineTests {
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

    @Test func secondDeviceOptInRequiresMatchingDataThenSyncsBothDirections() async throws {
        let id = "printing_it-IT"
        let old = try SyncEnvelopeMapper.envelope(ownership: .init(variantID: id, copiesCount: 2),
                                                  updatedAt: fixedNow.addingTimeInterval(-30))
        let provider = FakeSyncProvider(initial: [old])
        await provider.setAccount("same-account")
        let device = FakeOwnershipRepository(initial: [.init(variantID: id, copiesCount: 3)])
        let store = InMemorySyncStateStore()
        let engine = UserDataSyncEngineImpl(provider: provider,
            repositories: .init(deck: nil, deckNote: nil, ownership: device, match: nil, matchup: nil, variant: nil, profile: nil),
            stateStore: store, clock: FixedSyncClock(date: fixedNow), requireEquivalentFirstSync: true)
        guard case .failed = await engine.setEnabled(true) else { Issue.record("Expected initial mismatch"); return }
        #expect(await provider.pushCount == 0)
        try await device.save(.init(variantID: id, copiesCount: 2))
        #expect(await engine.syncNow() == .idle(lastSyncAt: fixedNow))
        #expect(await provider.pushCount == 0)
        try await device.save(.init(variantID: id, copiesCount: 4))
        #expect(await engine.syncNow() == .idle(lastSyncAt: fixedNow))
        #expect(await provider.pushCount == 1)
        let cloudEdit = try SyncEnvelopeMapper.envelope(ownership: .init(variantID: id, copiesCount: 7), updatedAt: fixedNow)
        await provider.replaceRemote(cloudEdit)
        #expect(await engine.syncNow() == .idle(lastSyncAt: fixedNow))
        #expect(try await device.ownership(for: id)?.copiesCount == 7)
    }

    @Test func concurrentRemoteEditRejectsStaleWriteWithoutAdvancingState() async throws {
        let id = "printing_it-IT"
        let prior = try SyncEnvelopeMapper.envelope(ownership: .init(variantID: id, copiesCount: 1),
                                                    updatedAt: fixedNow.addingTimeInterval(-30))
        let remoteEdit = try SyncEnvelopeMapper.envelope(ownership: .init(variantID: id, copiesCount: 9), updatedAt: fixedNow)
        let provider = FakeSyncProvider(initial: [prior])
        let gate = AsyncGate()
        await provider.setPushGate(gate)
        let state = InMemorySyncStateStore()
        let edited = CardOwnership(variantID: id, copiesCount: 2, updatedAt: fixedNow.addingTimeInterval(-5))
        let engine = makeEngine(provider: provider, decks: nil,
                                ownership: FakeOwnershipRepository(initial: [edited]), stateStore: state)
        let pass = Task { await engine.setEnabled(true) }
        await gate.waitUntilEntered()
        await provider.replaceRemote(remoteEdit)
        await gate.open()
        guard case .failed = await pass.value else { Issue.record("Expected conditional write conflict"); return }
        #expect(await provider.records.contains(remoteEdit))
        #expect(await provider.pushCount == 0)
        #expect(state.load().lastSyncAt == nil)
    }

    @Test func intentionalLocalResetPausesSyncAndRestoresWithoutCloudDeletion() async throws {
        let id = "printing_it-IT"
        let remote = try SyncEnvelopeMapper.envelope(ownership: .init(variantID: id, copiesCount: 2), updatedAt: fixedNow)
        let provider = FakeSyncProvider(initial: [remote])
        let device = FakeOwnershipRepository(initial: [.init(variantID: id, copiesCount: 2)])
        let store = InMemorySyncStateStore()
        let engine = makeEngine(provider: provider, decks: nil, ownership: device, stateStore: store)
        _ = await engine.setEnabled(true)
        try await engine.prepareForLocalOwnershipReset()
        try await device.deleteOwnership(for: id)
        #expect(await engine.syncNow() == .off)
        #expect(store.load().suspectKinds?.contains(.ownership) == true)
        _ = await engine.setEnabled(true)
        #expect(try await device.ownership(for: id)?.copiesCount == 2)
        #expect(await provider.records.contains(where: { $0.id == remote.id && !$0.isTombstone }))
    }

    @Test func boundAccountChangeDoesNotReadOrUploadSecondAccount() async throws {
        let provider = FakeSyncProvider()
        await provider.setAccount("first-account")
        let store = InMemorySyncStateStore()
        let engine = makeEngine(provider: provider, decks: FakeDeckRepository(initial: [Deck(name: "Private")]),
                                ownership: nil, stateStore: store)
        #expect(await engine.setEnabled(true) == .idle(lastSyncAt: fixedNow))
        #expect(store.load().accountIdentity == "first-account")
        let pulls = await provider.pullCount
        let pushes = await provider.pushCount
        await provider.setAccount("second-account")
        guard case .failed = await engine.syncNow() else { Issue.record("Expected account mismatch"); return }
        #expect(await provider.pullCount == pulls)
        #expect(await provider.pushCount == pushes)
        #expect(store.load().accountIdentity == "first-account")
    }

    @Test
    func test_syncIsOffByDefault_andProviderUntouched() async {
        let provider = FakeSyncProvider()
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(), ownership: FakeOwnershipRepository()
        )
        let status = await engine.syncNow()
        #expect(status == .off)
        let pulls = await provider.pullCount
        let pushes = await provider.pushCount
        #expect(pulls == 0)
        #expect(pushes == 0)
    }

    @Test
    func test_enableWhenUnavailable_staysOffWithReason() async {
        let provider = FakeSyncProvider(availability: .unavailable(reason: .noAccount))
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(), ownership: FakeOwnershipRepository()
        )
        let status = await engine.setEnabled(true)
        #expect(status == .unavailable(reason: .noAccount))
        let pushes = await provider.pushCount
        #expect(pushes == 0)
    }

    @Test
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
        #expect(status == .idle(lastSyncAt: fixedNow))
        var remote = await provider.records
        #expect(Set(remote.map(\.kind)) == [.deck, .ownership, .profile])
        // Unknown-age deck is stamped at first sync, ownership keeps its own.
        #expect((remote.first { $0.kind == .deck }?.updatedAt) == fixedNow)
        #expect((remote.first { $0.kind == .ownership }?.updatedAt) == Date(timeIntervalSince1970: 1_700_000_000))

        _ = await engine.syncNow()
        remote = await provider.records
        let pushedBatches = await provider.pushedBatches
        #expect((pushedBatches.count) == 1, Comment(rawValue: "unchanged records must not be re-pushed"))
        #expect((remote.count) == 3)
    }

    @Test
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
        #expect((appliedDecks.first?.name) == "Remote name")
        let appliedOwnership = try await ownership.ownership(for: "sv10-001_en-US")
        #expect((appliedOwnership?.copiesCount) == 4)
        #expect((appliedOwnership?.updatedAt) == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test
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
        #expect((tombstone?.isTombstone) == true)
        #expect((tombstone?.deletedAt) == fixedNow)
    }

    @Test
    func test_envelopeMapperRoundTrip_andCloudKitRecordMapping() throws {
        let ownership = CardOwnership(variantID: "sv10-001_it-IT", copiesCount: 2)
        let stamp = Date(timeIntervalSince1970: 1_700_000_000)
        let envelope = try SyncEnvelopeMapper.envelope(ownership: ownership, updatedAt: stamp)
        let decoded = try SyncEnvelopeMapper.ownership(from: envelope)
        #expect((decoded.variantID) == (ownership.variantID))
        #expect((decoded.copiesCount) == 2)
        #expect((decoded.updatedAt) == stamp)

        let zoneID = CKRecordZone.ID(zoneName: CloudKitUserDataSyncProvider.zoneName)
        let record = CloudKitUserDataSyncProvider.record(from: envelope, zoneID: zoneID)
        #expect((CloudKitUserDataSyncProvider.envelope(from: record)) == envelope)
        // Record names must stay in CloudKit's safe charset.
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        #expect(record.recordID.recordName.unicodeScalars.allSatisfy { allowed.contains($0) })
    }
    // MARK: - Unavailable kinds

    @Test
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
        #expect(status == .idle(lastSyncAt: fixedNow))
        let remote = await provider.records
        let deckRecord = remote.first { $0.kind == .deck }
        #expect((deckRecord?.isTombstone) == false, Comment(rawValue: "unavailable kind must not tombstone the cloud copy"))
        #expect(remote.contains { $0.kind == .ownership })
        #expect((store.load().entries["deck:\(remoteDeck.id.uuidString)"]) == deckEntry, Comment(rawValue: "unavailable kind state entry must be preserved verbatim"))
        let pushedBatches = await provider.pushedBatches
        let pushed = pushedBatches.flatMap { $0 }
        #expect(!(pushed.contains { $0.kind == .deck }))
    }

    @Test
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
        #expect(status == .idle(lastSyncAt: fixedNow))
        let remote = await provider.records
        #expect((remote.first { $0.kind == .match }?.isTombstone) == false)
        #expect((store.load().entries["match:\(match.id.uuidString)"]) == matchEntry)
        let pushedBatches = await provider.pushedBatches
        let pushed = pushedBatches.flatMap { $0 }
        #expect(!(pushed.contains { $0.kind == .match }))
    }

    // MARK: - Envelope validation

    @Test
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
        #expect(status == .idle(lastSyncAt: fixedNow), Comment(rawValue: "one invalid record must not block the sync"))
        let appliedOwnership = try await ownership.ownership(for: "sv10-001_en-US")
        #expect((appliedOwnership?.copiesCount) == 4)
        let localDecks = try await decks.decks()
        #expect((localDecks.first?.name) == "Local deck")
        let remote = await provider.records
        #expect(remote.contains(invalidDeck), Comment(rawValue: "invalid record must be left untouched in the cloud"))
    }

    @Test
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
        #expect(status == .idle(lastSyncAt: fixedNow))
        let appliedDecks = try await decks.decks()
        #expect((appliedDecks.map(\.name)) == ["Remote deck"])
        let appliedOwnership = try await ownership.ownership(for: "sv10-001_en-US")
        #expect(appliedOwnership == nil, Comment(rawValue: "out-of-bounds quantity must not be applied"))
    }

    @Test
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
        #expect((applied?.copiesCount) == 4)
        #expect((applied?.updatedAt) == fixedNow, Comment(rawValue: "future stamp must clamp to now"))
        #expect((store.load().entries["ownership:sv10-001_en-US"]?.updatedAt) == fixedNow)
        let remote = await provider.records
        #expect((remote.first { $0.kind == .ownership }?.updatedAt) == fixedNow, Comment(rawValue: "clamped envelope is pushed back so the cloud copy heals"))
    }

    @Test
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
        #expect(status == .idle(lastSyncAt: fixedNow), Comment(rawValue: "orphan note must not fail the sync"))
        let appliedOwnership = try await ownership.ownership(for: "sv10-001_en-US")
        #expect((appliedOwnership?.copiesCount) == 3)
        let appliedNotes = await notes.allNotes()
        #expect(appliedNotes.isEmpty)

        // Second sync: the orphan is skipped again, never tombstoned.
        _ = await engine.syncNow()
        let remote = await provider.records
        #expect((remote.first { $0.kind == .deckNote }?.isTombstone) == false)
    }

    // MARK: - Opt-out during sync

    @Test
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
        #expect(offStatus == .off)
        await gate.open()
        let enableStatus = await enabling.value
        #expect(enableStatus == .off)
        let pushes = await provider.pushCount
        #expect(pushes == 0, Comment(rawValue: "opt-out during pull must abort before any push"))
        let status = await engine.status()
        #expect(status == .off)
    }

    @Test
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
        #expect(enableStatus == .off)
        // The push already in flight landed, but state must not claim
        // a completed sync under an opt-out.
        #expect(!(store.load().isEnabled))
        #expect((store.load().lastSyncAt) == nil)
        #expect(store.load().entries.isEmpty)
    }

    // MARK: - State save failures

    @Test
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
            Issue.record(Comment(rawValue: "state save failure must surface as failed, got \(status)"))
            return
        }
        let retryStatus = await engine.syncNow()
        #expect(retryStatus == .idle(lastSyncAt: fixedNow))
        let pushedBatches = await provider.pushedBatches
        #expect((pushedBatches.count) == 1, Comment(rawValue: "retry must not re-push what already landed"))
    }

    @Test
    func test_optInSaveFailure_providerUntouched() async {
        let provider = FakeSyncProvider()
        let store = InMemorySyncStateStore(failingSaveNumbers: [1])
        let engine = makeEngine(
            provider: provider, decks: FakeDeckRepository(),
            ownership: FakeOwnershipRepository(), stateStore: store
        )

        let status = await engine.setEnabled(true)
        guard case .failed = status else {
            Issue.record(Comment(rawValue: "opt-in save failure must surface as failed, got \(status)"))
            return
        }
        let pulls = await provider.pullCount
        #expect(pulls == 0)
    }

    // MARK: - Repository failure / suspect kinds

    @Test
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
            Issue.record(Comment(rawValue: "repository failure must abort the sync, got \(failedStatus)"))
            return
        }
        #expect(store.load().suspectKinds?.contains(.deck) ?? false)
        var pushes = await provider.pushCount
        #expect(pushes == 0)

        // Archive recovered to empty: the suspect kind must not
        // tombstone the cloud deck; instead the cloud copy
        // repopulates the local archive and the suspect mark clears.
        let status = await engine.syncNow()
        #expect(status == .idle(lastSyncAt: fixedNow))
        let localDecks = try await decks.decks()
        #expect((localDecks.map(\.name)) == ["Cloud deck"])
        let remote = await provider.records
        #expect((remote.first { $0.kind == .deck }?.isTombstone) == false)
        let pushedBatches = await provider.pushedBatches
        let pushed = pushedBatches.flatMap { $0 }
        #expect(!(pushed.contains { $0.kind == .deck && $0.isTombstone }))
        #expect(!(store.load().suspectKinds?.contains(.deck) ?? false))
        pushes = await provider.pushCount
        #expect(pushes >= 0)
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
    private var account: String?

    var pushCount: Int { pushedBatches.count }

    init(
        availability: UserDataSyncAvailability = .available,
        initial: [SyncRecordEnvelope] = []
    ) {
        availabilityResult = availability
        records = initial
    }

    func availability() async -> UserDataSyncAvailability { availabilityResult }
    func accountIdentity() async throws -> String? { account }
    func setAccount(_ value: String?) { account = value }
    func replaceRemote(_ value: SyncRecordEnvelope) {
        records.removeAll { $0.id == value.id }
        records.append(value)
    }

    func setPullGate(_ gate: AsyncGate) { pullGate = gate }
    func setPushGate(_ gate: AsyncGate) { pushGate = gate }

    func push(_ newRecords: [SyncRecordEnvelope], expected: [SyncRecordEnvelope], account: String?) async throws {
        if let pushGate {
            await pushGate.wait()
        }
        guard !newRecords.isEmpty else { return }
        guard account == self.account else { throw CloudKitSyncConflict.accountChanged }
        for record in newRecords {
            guard expected.first(where: { $0.id == record.id }) == records.first(where: { $0.id == record.id }) else {
                throw CloudKitSyncConflict.snapshotChanged
            }
        }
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
