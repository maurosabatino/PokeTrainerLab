import PokeTrainerLabData
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class OfflineDownloadTests: XCTestCase {
    func test_offlineProgressLimiterCoalescesBurstsBeforeMainActorDelivery() {
        let limiter = OfflineProgressLimiter()
        let start = ContinuousClock.now
        XCTAssertTrue(limiter.admit(now: start))
        XCTAssertEqual((0..<20_000).count { _ in limiter.admit(now: start) }, 0)
        XCTAssertFalse(limiter.admit(now: start + .milliseconds(124)))
        XCTAssertTrue(limiter.admit(now: start + .milliseconds(125)))
    }

    func test_completedSetsResumeWithoutRefetchingBrandingOrBulkDownloadingCardImages() async throws {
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
        // Branding completion persists: the resumed pass recounts
        // nothing and publishes no progress. Card artwork never bulk.
        XCTAssertEqual(imageRequests, ["branding:one", "branding:two"])
        XCTAssertNil(worker.progress)
        let restored = OfflineDownloadState(preferences: fixture.preferences)
        XCTAssertTrue(restored.isComplete(second))
        XCTAssertTrue(restored.isBrandingSettled(first))
        XCTAssertTrue(restored.isBrandingSettled(second))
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

    func test_optedInCardImageFailurePreventsReportingFullDownloadSuccess() async throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        state.setCardImageOptIn(true, for: set("one"))
        let worker = BackgroundCardSyncCoordinator()
        let result = await worker.start(configuration(
            sets: [set("one")], state: state, sync: OfflineSyncStub(),
            images: OfflineImageStub(failsKind: .cardImages)
        )).value
        XCTAssertFalse(result)
        XCTAssertEqual(worker.failedSetCodes, ["one"])
        // Data checkpoint is separate: the set's cards stay complete.
        XCTAssertTrue(state.isComplete(set("one")))
    }

    func test_brandingFailureDoesNotFailDataDownloadOrCheckpoint() async throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        let worker = BackgroundCardSyncCoordinator()
        let result = await worker.start(configuration(
            sets: [set("one")], state: state, sync: OfflineSyncStub(),
            images: OfflineImageStub(failsKind: .setBranding)
        )).value
        XCTAssertTrue(result)
        XCTAssertTrue(worker.failedSetCodes.isEmpty)
        XCTAssertTrue(state.isComplete(set("one")))
        // The failure is negative-cached: settled within the TTL, so
        // the next launch does not retry the network for this set.
        XCTAssertTrue(state.isBrandingSettled(set("one")))
    }

    func test_brandingFailureRetriesOnlyAfterTTLAndSignatureChangeReopens() throws {
        let fixture = try state()
        defer { fixture.cleanUp() }
        let state = fixture.state
        let failedAt = Date(timeIntervalSince1970: 1_000_000)
        state.markBrandingFailed(set("one"), now: failedAt)
        XCTAssertTrue(state.isBrandingSettled(set("one"), now: failedAt.addingTimeInterval(3600)))
        let afterTTL = failedAt.addingTimeInterval(OfflineDownloadState.brandingFailureTTL + 1)
        XCTAssertFalse(state.isBrandingSettled(set("one"), now: afterTTL))
        state.markBrandingComplete(set("one", hash: "old"))
        XCTAssertTrue(state.isBrandingSettled(set("one", hash: "old"), now: afterTTL))
        XCTAssertFalse(state.isBrandingSettled(set("one", hash: "new"), now: afterTTL))
        state.clearBrandingState()
        XCTAssertFalse(state.isBrandingSettled(set("one", hash: "old"), now: afterTTL))
    }

    func test_onlyOptedInSetsDownloadCardImagesInBulk() async throws {
        let fixture = try state()
        let state = fixture.state
        defer { fixture.cleanUp() }
        state.setCardImageOptIn(true, for: set("two"))
        let images = OfflineImageStub()
        let worker = BackgroundCardSyncCoordinator()
        let result = await worker.start(configuration(
            sets: [set("one"), set("two")], state: state, sync: OfflineSyncStub(), images: images
        )).value
        let calls = await images.calls
        XCTAssertTrue(result)
        XCTAssertEqual(calls, ["branding:one", "branding:two", "cards:two"])
    }

    func test_optedInArtworkSuccessDoesNotRecheckEveryLaunch() async throws {
        let fixture = try state()
        defer { fixture.cleanUp() }
        let cardSet = set("mep")
        fixture.state.setCardImageOptIn(true, for: cardSet)
        let sync = OfflineSyncStub()
        let images = OfflineImageStub()
        let worker = BackgroundCardSyncCoordinator()
        let first = await worker.start(configuration(sets: [cardSet], state: fixture.state, sync: sync, images: images)).value
        let restored = OfflineDownloadState(preferences: fixture.preferences)
        var phases: [BackgroundCardSyncCoordinator.Progress.Phase] = []
        worker.onProgress = { phases.append($0.phase) }
        let resumed = await worker.start(configuration(sets: [cardSet], state: restored, sync: sync, images: images)).value
        let calls = await images.calls
        XCTAssertTrue(first && resumed)
        XCTAssertEqual(calls, ["branding:mep", "cards:mep"])
        XCTAssertTrue(phases.isEmpty)
        XCTAssertFalse(restored.isCardArtworkSettled(set("mep", hash: "updated")))
    }

    func test_failedArtworkBacksOffSilentlyUntilManualRetryOrExpiry() async throws {
        let fixture = try state()
        defer { fixture.cleanUp() }
        let cardSet = set("mep")
        fixture.state.setCardImageOptIn(true, for: cardSet)
        let sync = OfflineSyncStub()
        let images = OfflineImageStub(failsKind: .cardImages)
        let worker = BackgroundCardSyncCoordinator()
        let config = configuration(sets: [cardSet], state: fixture.state, sync: sync, images: images)
        let first = await worker.start(config).value
        let resumed = await worker.start(config).value
        let calls = await images.calls
        XCTAssertFalse(first)
        XCTAssertFalse(resumed, "A deferred failure is not a successful offline download")
        XCTAssertEqual(calls, ["branding:mep", "cards:mep"])
        let checkAfterExpiry = Date().addingTimeInterval(OfflineDownloadState.cardImageFailureTTL + 1)
        XCTAssertFalse(fixture.state.isCardArtworkSettled(cardSet, now: checkAfterExpiry))
        fixture.state.clearCardArtworkState(for: cardSet)
        let retry = OfflineImageStub()
        let manuallyResumed = await worker.start(configuration(
            sets: [cardSet], state: fixture.state, sync: sync, images: retry
        )).value
        let retryCalls = await retry.calls
        XCTAssertTrue(manuallyResumed)
        XCTAssertEqual(retryCalls, ["cards:mep"])
    }

    func test_legacyRequestedDownloadHasNoCardImageOptIn() throws {
        let fixture = try state()
        defer { fixture.cleanUp() }
        // Simulates an install from before the policy: a pending request and
        // checkpoints exist, the opt-in key was never written.
        fixture.state.request(language: .english)
        fixture.state.markComplete(set("one"))
        let restored = OfflineDownloadState(preferences: fixture.preferences)
        XCTAssertTrue(restored.isRequested)
        XCTAssertEqual(restored.imagePolicy, .dataAndBrandingOnly)
        XCTAssertFalse(restored.isCardImageOptedIn(set("one")))
        XCTAssertEqual(restored.optedInImageSetCount, 0)
        restored.setCardImageOptIn(true, for: set("one"))
        XCTAssertTrue(OfflineDownloadState(preferences: fixture.preferences).isCardImageOptedIn(set("one")))
        restored.setCardImageOptIn(false, for: set("one"))
        XCTAssertFalse(restored.isCardImageOptedIn(set("one")))
        restored.reset()
        XCTAssertEqual(restored.optedInImageSetCount, 0)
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
    let failsKind: ImagePrefetchRequest.Kind?
    private(set) var calls: [String] = []
    init(failsKind: ImagePrefetchRequest.Kind? = nil) {
        self.failsKind = failsKind
    }

    func execute(
        request: ImagePrefetchRequest,
        language _: CardLanguage,
        onProgress: (@Sendable (ImagePrefetchProgress) -> Void)?
    ) async -> ImagePrefetchResult {
        let label = request.kind == .setBranding ? "branding" : "cards"
        calls.append(contentsOf: request.sets.map { "\(label):\($0.code)" })
        onProgress?(.init(total: 1, completed: 1))
        return .init(total: 1, completed: 1, failed: failsKind == request.kind ? 1 : 0)
    }
}
