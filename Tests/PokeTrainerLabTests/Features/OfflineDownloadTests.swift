import PokeTrainerLabData
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class OfflineDownloadTests: XCTestCase {
    func test_completedSetsResumeWithoutRefetchingButImagesAreRechecked() async throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        let first = set("one")
        let second = set("two")
        state.markComplete(first)
        let sync = OfflineSyncStub()
        let images = OfflineImageStub()
        let worker = BackgroundCardSyncCoordinator()
        let config = configuration(sets: [first, second], state: state, sync: sync, images: images)
        let initial = await worker.start(config).value
        let resumed = await worker.start(config).value
        XCTAssertTrue(initial)
        XCTAssertTrue(resumed)
        let requests = await sync.calls
        let imageRequests = await images.calls
        XCTAssertEqual(requests, ["two"])
        XCTAssertEqual(imageRequests, ["one", "two", "one", "two"])
        XCTAssertTrue(OfflineDownloadState(preferences: fixture.preferences).isComplete(second))
    }

    func test_partialCatalogAndImportedFinishesDoNotCountAsComplete() async throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        let cards = [card("one-1"), card("one-1-reverse", foil: "reverse"), card("one-1-holo", foil: "holo")]
        let sync = OfflineSyncStub()
        let worker = BackgroundCardSyncCoordinator()
        let config = configuration(sets: [set("one", count: 2)], state: state, sync: sync, cards: cards)
        let success = await worker.start(config).value
        XCTAssertTrue(success)
        let requests = await sync.calls
        XCTAssertEqual(requests, ["one"])
    }

    func test_failedSetIsNotCheckpointedAndIsRetriedAfterRelaunch() async throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        let sets = [set("one"), set("two")]
        let worker = BackgroundCardSyncCoordinator()
        let failing = OfflineSyncStub(failures: ["two"])
        let initial = await worker.start(configuration(sets: sets, state: state, sync: failing)).value
        XCTAssertFalse(initial)
        XCTAssertTrue(state.isComplete(sets[0]))
        XCTAssertFalse(state.isComplete(sets[1]))
        let resumedSync = OfflineSyncStub()
        let restored = OfflineDownloadState(preferences: fixture.preferences)
        let resumed = await worker.start(configuration(sets: sets, state: restored, sync: resumedSync)).value
        let retried = await resumedSync.calls
        XCTAssertTrue(resumed)
        XCTAssertEqual(retried, ["two"])
    }

    func test_cancellationDoesNotCommitCurrentSetOrLeaveStaleProgress() async throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        let sync = OfflineSyncStub(blocks: true)
        let worker = BackgroundCardSyncCoordinator()
        let currentSet = set("one")
        let work = worker.start(configuration(sets: [currentSet], state: state, sync: sync))
        await sync.waitUntilStarted()
        worker.stop()
        let success = await work.value
        XCTAssertFalse(success)
        XCTAssertFalse(state.isComplete(currentSet))
        XCTAssertFalse(worker.isRunning)
        XCTAssertNil(worker.progress)
    }

    func test_updatedSetSignatureRequiresRefreshEvenWhenRowCountMatches() async throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        state.markComplete(set("one", hash: "old"))
        let updated = set("one", hash: "new")
        let sync = OfflineSyncStub()
        let worker = BackgroundCardSyncCoordinator()
        let result = await worker.start(configuration(sets: [updated], state: state, sync: sync, cards: [card("one-1")])).value
        let calls = await sync.calls
        XCTAssertTrue(result)
        XCTAssertEqual(calls, ["one"])
        XCTAssertTrue(state.isComplete(updated))
    }

    func test_imageFailurePreventsReportingFullDownloadSuccess() async throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        let worker = BackgroundCardSyncCoordinator()
        let result = await worker.start(configuration(
            sets: [set("one")], state: state, sync: OfflineSyncStub(), images: OfflineImageStub(fails: true)
        )).value
        XCTAssertFalse(result)
        XCTAssertEqual(worker.failedSetCodes, ["one"])
    }

    func test_requestAndPausePersistWithoutLosingCompletedSets() throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        state.request(language: .appDefault)
        state.markComplete(set("one"))
        let restored = OfflineDownloadState(preferences: fixture.preferences)
        XCTAssertTrue(restored.isRequested)
        XCTAssertEqual(restored.language, .appDefault)
        restored.pause()
        XCTAssertFalse(state.isRequested)
        XCTAssertTrue(state.isPaused)
        XCTAssertTrue(state.isComplete(set("one")))
        restored.request(language: .english)
        XCTAssertFalse(state.isPaused)
        restored.reset()
        XCTAssertFalse(state.isComplete(set("one")))
    }

    private struct StateFixture {
        let state: OfflineDownloadState
        let preferences: UserDefaults
        let suite: String
        func cleanUp() {
            preferences.removePersistentDomain(forName: suite)
        }
    }

    private func state() throws -> StateFixture {
        let suite = "OfflineDownloadTests-\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        return StateFixture(state: OfflineDownloadState(preferences: preferences), preferences: preferences, suite: suite)
    }

    private func set(_ code: String, count: Int = 1, hash: String = "") -> CardSet {
        CardSet(
            id: code,
            code: code,
            name: code,
            abbreviation: code,
            language: .english,
            recordsCount: count,
            totalCount: count,
            hash: hash,
            seriesID: "test",
            sortOrder: 0
        )
    }

    private func card(_ id: String, foil: String? = nil) -> PokemonCard {
        PokemonCard(
            id: id, identity: CardIdentity(variantID: id, functionalCardID: id, deckLimitID: id, localizedNameKey: id),
            name: id, cardType: .pokemon, language: .english, setCode: "one",
            collectorNumber: CollectorNumber(full: "1", numerator: "1", denominator: "", numeric: 1),
            foil: foil.map { CardFoil(type: $0) }, sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil)
        )
    }

    private func configuration(
        sets: [CardSet], state: OfflineDownloadState, sync: OfflineSyncStub,
        images: OfflineImageStub? = nil, cards: [PokemonCard] = []
    ) -> BackgroundDownloadConfiguration {
        BackgroundDownloadConfiguration(
            orchestrator: sync, cardSetRepository: OfflineSetStub(values: sets), cardRepository: OfflineCardsStub(values: cards),
            language: .english, checkpoints: state, imagePrefetch: images, imageProgress: ImagePrefetchCoordinator(), logger: nil
        )
    }
}

private struct OfflineSetStub: CardSetRepository {
    let values: [CardSet]
    func sets(language _: CardLanguage) async throws -> [CardSet] {
        values
    }

    func setsBySeries(language _: CardLanguage) async throws -> [(Series, [CardSet])] {
        []
    }
}

private struct OfflineCardsStub: CardRepository {
    let values: [PokemonCard]
    func cards() async throws -> [PokemonCard] {
        values
    }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        values.filter { $0.setCode == set.code }
    }

    func card(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard {
        guard let card = values.first(where: { $0.id == id && $0.language == language }) else {
            throw URLError(.fileDoesNotExist)
        }
        return card
    }

    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        values
    }

    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        values
    }

    func cards(setAbbreviation _: String, collectorNumber _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        values
    }
}

private actor OfflineSyncStub: BackgroundSetSyncing {
    let failures: Set<String>
    let blocks: Bool
    private(set) var calls: [String] = []
    private var started = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    init(failures: Set<String> = [], blocks: Bool = false) {
        self.failures = failures
        self.blocks = blocks
    }

    func waitUntilStarted() async {
        if started {
            return
        }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func syncCards(setCode: String, language: CardLanguage, onProgress: (@Sendable (Int, Int) -> Void)?) async -> SyncResult {
        calls.append(setCode)
        started = true
        startWaiter?.resume()
        startWaiter = nil
        if blocks {
            try? await Task.sleep(for: .seconds(3600))
        }
        onProgress?(1, 1)
        let failed = failures.contains(setCode) || Task.isCancelled
        return SyncResult(provider: .tcgDex, failures: failed ? [
            SyncFailure(stage: .cards, language: language, setCode: setCode, message: "test failure")
        ] : [])
    }
}

private actor OfflineImageStub: BackgroundImagePrefetching {
    let fails: Bool
    private(set) var calls: [String] = []
    init(fails: Bool = false) {
        self.fails = fails
    }

    func execute(
        sets: [CardSet],
        language _: CardLanguage,
        onProgress: (@Sendable (ImagePrefetchProgress) -> Void)?
    ) async -> ImagePrefetchResult {
        calls.append(contentsOf: sets.map(\.code))
        onProgress?(.init(total: 1, completed: 1))
        return .init(total: 1, completed: 1, failed: fails ? 1 : 0)
    }
}
