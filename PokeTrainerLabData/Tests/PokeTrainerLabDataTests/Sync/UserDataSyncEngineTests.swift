import CloudKit
import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class UserDataSyncEngineTests: XCTestCase {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeEngine(
        provider: FakeSyncProvider,
        decks: FakeDeckRepository,
        ownership: FakeOwnershipRepository,
        profile: FakeProfileRepository = FakeProfileRepository()
    ) -> UserDataSyncEngineImpl {
        UserDataSyncEngineImpl(
            provider: provider,
            repositories: UserDataSyncRepositories(
                deck: decks, deckNote: nil, ownership: ownership,
                match: nil, matchup: nil, variant: nil, profile: profile
            ),
            stateStore: InMemorySyncStateStore(),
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
}

// MARK: - Fakes

private struct FixedSyncClock: UserDataSyncClock {
    let date: Date
    func now() -> Date { date }
}

private final class InMemorySyncStateStore: UserDataSyncStateStore, @unchecked Sendable {
    private let lock = NSLock()
    private var state = UserDataSyncState()

    func load() -> UserDataSyncState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    func save(_ state: UserDataSyncState) {
        lock.lock()
        self.state = state
        lock.unlock()
    }
}

private actor FakeSyncProvider: UserDataSyncProvider {
    private let availabilityResult: UserDataSyncAvailability
    private(set) var records: [SyncRecordEnvelope]
    private(set) var pullCount = 0
    private(set) var pushedBatches: [[SyncRecordEnvelope]] = []

    var pushCount: Int { pushedBatches.count }

    init(
        availability: UserDataSyncAvailability = .available,
        initial: [SyncRecordEnvelope] = []
    ) {
        availabilityResult = availability
        records = initial
    }

    func availability() async -> UserDataSyncAvailability { availabilityResult }

    func push(_ newRecords: [SyncRecordEnvelope]) async throws {
        guard !newRecords.isEmpty else { return }
        pushedBatches.append(newRecords)
        for record in newRecords {
            records.removeAll { $0.id == record.id }
            records.append(record)
        }
    }

    func pull(since: Date?) async throws -> [SyncRecordEnvelope] {
        pullCount += 1
        return records
    }
}

private actor FakeDeckRepository: DeckRepository {
    private var storage: [Deck]

    init(initial: [Deck] = []) { storage = initial }

    func decks() async throws -> [Deck] { storage }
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
