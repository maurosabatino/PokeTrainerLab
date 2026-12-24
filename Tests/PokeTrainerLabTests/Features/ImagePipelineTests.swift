import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import UIKit
import Foundation
import Testing
@testable import PokeTrainerLab

/// The disk-backed pipeline behind `PTLImagePipeline`: candidate
/// fallback, disk-only prefetch, download coalescing and cache
/// accounting, against a stubbed `URLSession` (no live network).
@Suite(.serialized)
final class ImagePipelineTests {
    private var directory: URL!
    private var session: URLSession!
    private var pipeline: ImagePipeline!
    private var defaults: UserDefaults!
    private var defaultsSuite: String!

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ImagePipelineTests-\(UUID().uuidString)", isDirectory: true)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ImageFixtureProtocol.self]
        session = URLSession(configuration: config)
        // Isolated winner store: remembered chains must not leak
        // between tests (or into the standard defaults).
        defaultsSuite = "ImagePipelineTests-\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: defaultsSuite))
        pipeline = ImagePipeline(
            directory: directory,
            winnerStore: ImageChainWinnerStore(defaults: defaults),
            session: session
        )
        ImageFixtureProtocol.resetCounts()
    }

    deinit {
        session.invalidateAndCancel()
        defaults.removePersistentDomain(forName: defaultsSuite)
        try? FileManager.default.removeItem(at: directory)
    }

    private func url(_ path: String) throws -> URL {
        try #require(URL(string: "https://example.com/\(path)"))
    }

    @Test
    func test_imageFallsBackAcrossCandidatesAndCachesWinner() async throws {
        let missing = try url("missing.png")
        let card = try url("card.png")
        let image = try await pipeline.image(
            for: PTLImageRequest(candidates: [missing, card], bucket: .thumbnail)
        )
        #expect((image.size.width) > 0)
        let cardCached = await pipeline.isCached(url: card)
        #expect(cardCached)
        let missingCached = await pipeline.isCached(url: missing)
        #expect(!missingCached)

        // Second load is served without another download.
        _ = try await pipeline.image(for: PTLImageRequest(url: card, bucket: .detail))
        #expect((ImageFixtureProtocol.count(forPath: "/card.png")) == 1)
        #expect((ImageFixtureProtocol.count(forPath: "/missing.png")) == 1)
    }

    @Test
    func test_gridRecoversExactItalianMalieFrontBeforeEnglishWhenScan404s() async throws {
        // Both actual reported printings have a verified localized front in
        // the bundled source index. The test substitutes only HTTP bytes.
        let samples = [("085", "fomantis", "0xc6a7e7bf"), ("089", "manectric", "0xc697bb59")]
        for (number, pokemon, archetype) in samples {
            let front = try #require(URL(string: "https://assets.tcgdex.net/it/me/me05/\(number)/high.webp"))
            let english = try #require(URL(string: "https://assets.tcgdex.net/en/me/me05/\(number)/high.webp"))
            let card = thumbnailCard(number: number, pokemon: pokemon, archetype: archetype,
                                     images: CardImages(front: front, englishFallback: english))
            let request = PTLImageRequest(candidates: card.images.frontCandidates, bucket: .thumbnail)
            let image = try await CardThumbnailArtwork.load(card: card, request: request, pipeline: pipeline,
                live: { _ in Issue.record("Live should not be needed when the localized Malie front succeeds"); return nil })
            #expect(image.size.width > 0)
            let maliePath = "/file/malie-io/tcgl/cards/png/it/me5/me5_it_\(number)_std.png"
            #expect(ImageFixtureProtocol.count(forPath: maliePath) == 1)
            #expect(ImageFixtureProtocol.count(forPath: english.path) == 0)
            #expect(ImageFixtureProtocol.count(forPath: front.path) == 1)

            // Re-enter the grid; no repeated missing-source HTTP request
            // and no duplicate download of a successful thumbnail.
            _ = try await CardThumbnailArtwork.load(card: card, request: request, pipeline: pipeline)
            #expect(ImageFixtureProtocol.count(forPath: front.path) == 1)
            #expect(ImageFixtureProtocol.count(forPath: maliePath) == 1)
        }
    }

    @Test
    func test_gridDoesNotResolveAlternateMetadataForExistingScan() async throws {
        let front = try url("card.png")
        let card = thumbnailCard(images: CardImages(front: front))
        let image = try await CardThumbnailArtwork.load(card: card,
            request: PTLImageRequest(candidates: card.images.frontCandidates), pipeline: pipeline,
            malie: { _ in Issue.record("Should not resolve Malie for an existing scan"); return nil },
            live: { _ in Issue.record("Should not resolve Live for an existing scan"); return nil })
        #expect(image.size.width > 0)
        #expect(ImageFixtureProtocol.count(forPath: front.path) == 1)
    }

    @Test
    func test_gridUsesVerifiedLiveFrontWhenMalieFailsAndBeforeEnglish() async throws {
        let unavailable = try url("missing-malie.png")
        let localized = try url("card-live.png")
        let english = try url("card-english.png")
        let card = thumbnailCard(images: CardImages(front: english, artworkLanguage: .english))
        let image = try await CardThumbnailArtwork.load(card: card,
            request: PTLImageRequest(candidates: card.images.frontCandidates), pipeline: pipeline,
            malie: { _ in CardImages(front: unavailable) },
            live: { _ in CardImages(front: localized, artworkLanguage: .italian) })
        #expect(image.size.width > 0)
        #expect(ImageFixtureProtocol.count(forPath: unavailable.path) == 1)
        #expect(ImageFixtureProtocol.count(forPath: localized.path) == 1)
        #expect(ImageFixtureProtocol.count(forPath: english.path) == 0)
    }

    @Test
    func test_gridFallsBackToExactEnglishAfterUnmappedLocalizedProviders() async throws {
        let english = try url("card-english.png")
        let card = thumbnailCard(images: CardImages(front: nil, englishFallback: english))
        let image = try await CardThumbnailArtwork.load(card: card,
            request: PTLImageRequest(candidates: card.images.frontCandidates), pipeline: pipeline,
            malie: { _ in nil }, live: { _ in nil })
        #expect(image.size.width > 0)
        #expect(ImageFixtureProtocol.count(forPath: english.path) == 1)
    }

    @Test
    func test_cancelledGridLoadNeverResolvesAlternatesOrFetches() async throws {
        let front = try url("card.png")
        let card = thumbnailCard(images: CardImages(front: front))
        let pipeline = self.pipeline!
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await CardThumbnailArtwork.load(card: card,
                request: PTLImageRequest(candidates: card.images.frontCandidates), pipeline: pipeline,
                malie: { _ in Issue.record("Unexpected deferred work after cancellation"); return nil },
                live: { _ in Issue.record("Unexpected deferred work after cancellation"); return nil })
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled image load must throw")
        } catch is CancellationError { }
        #expect(ImageFixtureProtocol.count(forPath: front.path) == 0)
    }

    @Test
    func test_missingSourceCacheIsSharedAcrossPrefetchAndVisibleAndClearedExplicitly() async throws {
        let missing = try url("missing.png")
        #expect(!(await pipeline.prefetch(.prefetch(url: missing))))
        do {
            _ = try await pipeline.image(for: PTLImageRequest(url: missing))
            Issue.record("Missing scan must not become an image")
        } catch let error as PTLImagePipelineError { #expect(error == .notFound) }
        #expect(ImageFixtureProtocol.count(forPath: missing.path) == 1)
        #expect(!(await pipeline.isCached(url: missing)))
        try await pipeline.clearCache()
        #expect(!(await pipeline.prefetch(.prefetch(url: missing))))
        #expect(ImageFixtureProtocol.count(forPath: missing.path) == 2)
    }

    @Test
    func test_temporaryHTTPErrorDoesNotEnterNegativeCache() async throws {
        for path in ["temporary.png", "throttled.png"] {
            let temporary = try url(path)
            #expect(!(await pipeline.prefetch(.prefetch(url: temporary))))
            #expect(!(await pipeline.prefetch(.prefetch(url: temporary))))
            #expect(ImageFixtureProtocol.count(forPath: temporary.path) == 2)
        }
    }

    @Test
    func test_negativeCacheExpiresAndEvictsOldestAtCapacity() throws {
        let first = try url("first.png")
        let second = try url("second.png")
        let third = try url("third.png")
        var cache = ImageMissingSourceCache(ttl: .seconds(60), capacity: 2)
        let now = ContinuousClock.now
        cache.insert(first, now: now)
        cache.insert(second, now: now.advanced(by: .seconds(1)))
        let firstIsCached = cache.contains(first, now: now)
        #expect(firstIsCached)
        cache.insert(third, now: now.advanced(by: .seconds(2)))
        let firstWasEvicted = !cache.contains(first, now: now.advanced(by: .seconds(2)))
        let secondIsCached = cache.contains(second, now: now.advanced(by: .seconds(59)))
        let secondHasExpired = !cache.contains(second, now: now.advanced(by: .seconds(61)))
        #expect(firstWasEvicted)
        #expect(secondIsCached)
        #expect(secondHasExpired)
    }

    private func thumbnailCard(number: String = "085", pokemon: String = "fomantis", archetype: String = "0xc6a7e7bf",
                               images: CardImages) -> CardSummary {
        let id = "me05-\(number)_it-IT"
        return CardSummary(id: id,
            identity: CardIdentity(variantID: id, functionalCardID: pokemon,
                                   deckLimitID: "decklimit_pokemon_\(pokemon)", localizedNameKey: pokemon, archetypeID: archetype),
            name: pokemon, cardType: .pokemon, language: .italian, setCode: "me05",
            collectorNumber: CollectorNumber(full: number, numerator: number, denominator: "", numeric: Int(number)),
            foil: CardFoil(type: "holo"), sourceProvider: .tcgDex, images: images)
    }

    @Test
    func test_legendHalvesShareOneDownloadAndDiskFileButNotDisplayPixels() async throws {
        let path = "/images/m6a/cards/m6a_151152_49uhte7p.webp"
        let base = "https://www.30th.pokemon-card.com\(path)"
        let upper = try #require(URL(string: base + "#ptl-m6a-151"))
        let lower = try #require(URL(string: base + "#ptl-m6a-152"))
        #expect((PTLPublishedArtworkRegion.source(for: try url("card.png#ptl-m6a-151")).region) == nil)
        #expect((PTLPublishedArtworkRegion.source(for: upper).url.absoluteString) == base)
        #expect((PTLPublishedArtworkRegion.source(for: lower).url.absoluteString) == base)

        async let previewUpper = pipeline.image(for: PTLImageRequest(url: upper, bucket: .fullscreen))
        async let previewLower = pipeline.image(for: PTLImageRequest(url: lower, bucket: .fullscreen))
        let (top, bottom) = try await (previewUpper, previewLower)
        let expected = CGSize(width: 800, height: 573)
        #expect((top.size) == expected)
        #expect((bottom.size) == expected)
        #expect((top.pngData()) != (bottom.pngData()))
        let cached = await pipeline.cachedURLs(among: [upper, lower])
        #expect(cached == [upper, lower])
        let warmed = await pipeline.prefetch(.prefetch(url: lower))
        #expect(warmed)
        let usage = await pipeline.usage()
        let counted = await pipeline.usageBytes(for: [upper, lower])
        #expect((usage.fileCount) == 1)
        #expect(counted == (usage.totalBytes))
        #expect((ImageFixtureProtocol.count(forPath: path)) == 1)
    }

    @Test
    func test_prefetchIsDiskOnlyAndReportsUsage() async throws {
        let card = try url("card.png")
        let warmed = await pipeline.prefetch(.prefetch(url: card))
        #expect(warmed)
        let cached = await pipeline.cachedURLs(among: [card, try url("missing.png")])
        #expect(cached == [card])

        let usage = await pipeline.usage()
        #expect((usage.fileCount) == 1)
        #expect((usage.totalBytes) > 0)
        let cardBytes = await pipeline.usageBytes(for: [card, card])
        #expect(cardBytes == (usage.totalBytes))

        // Already on disk: prefetching again does not re-download.
        let warmedAgain = await pipeline.prefetch(.prefetch(url: card))
        #expect(warmedAgain)
        #expect((ImageFixtureProtocol.count(forPath: "/card.png")) == 1)
    }

    @Test
    func test_diskCapRetainsRecentlyReadFileAndEvictsOldestAfterSuccessiveWrites() async throws {
        let first = try url("card-first.png")
        let second = try url("card-second.png")
        let third = try url("card-third.png")
        let fourth = try url("card-fourth.png")
        _ = await pipeline.prefetchCandidate(first, priority: .prefetch)
        let firstUsage = await pipeline.usage()
        #expect((firstUsage.totalBytes) > 0)
        let limited = ImagePipeline(
            directory: directory, maxDiskBytes: firstUsage.totalBytes * 2,
            winnerStore: ImageChainWinnerStore(defaults: defaults), session: session
        )
        _ = await limited.prefetchCandidate(second, priority: .prefetch)
        _ = try await limited.image(forCandidate: first, bucket: .thumbnail, priority: .visible)
        _ = await limited.prefetchCandidate(third, priority: .prefetch)
        let cachedAfterThird = await limited.cachedURLs(among: [first, second, third])
        #expect(cachedAfterThird == [first, third])

        _ = await limited.prefetchCandidate(fourth, priority: .prefetch)
        let cachedAfterFourth = await limited.cachedURLs(among: [first, second, third, fourth])
        #expect(cachedAfterFourth == [third, fourth])
        let finalUsage = await limited.usage()
        #expect((finalUsage.fileCount) == 2)
        let diskLimit = await limited.maxDiskBytes
        #expect(finalUsage.totalBytes <= diskLimit)
        #expect((ImageFixtureProtocol.count(forPath: first.path)) == 1)
    }

    @Test
    func test_clearCacheAndExplicitEnforcementStillAccountForExistingFiles() async throws {
        let card = try url("card.png")
        let limited = ImagePipeline(
            directory: directory, maxDiskBytes: 1,
            winnerStore: ImageChainWinnerStore(defaults: defaults), session: session
        )
        let stored = await limited.prefetchCandidate(card, priority: .prefetch)
        let oversized = await limited.usage()
        #expect(stored)
        #expect((oversized.fileCount) == 1, Comment(rawValue: "The active write remains protected"))
        await limited.enforceDiskCap()
        let enforced = await limited.usage()
        #expect((enforced.fileCount) == 0)
        _ = await limited.prefetchCandidate(card, priority: .prefetch)
        try await limited.clearCache()
        let cleared = await limited.usage()
        #expect((cleared.totalBytes) == 0)
    }

    @Test
    func test_prefetchFailureIsNotCached() async throws {
        let missing = try url("missing.png")
        let warmed = await pipeline.prefetch(.prefetch(url: missing))
        #expect(!warmed)
        let cached = await pipeline.isCached(url: missing)
        #expect(!cached)
    }

    @Test
    func test_concurrentRequestsForSameURLShareOneDownload() async throws {
        let card = try url("card.png")
        async let first = pipeline.image(for: PTLImageRequest(url: card, bucket: .thumbnail))
        async let second = pipeline.image(for: PTLImageRequest(url: card, bucket: .detail))
        _ = try await (first, second)
        #expect((ImageFixtureProtocol.count(forPath: "/card.png")) == 1)
    }

    /// The winner survives a new pipeline instance (app relaunch):
    /// the dead first candidate is not re-requested even though the
    /// winner itself is served from disk.
    @Test
    func test_chainWinnerPersistsAcrossPipelineInstances() async throws {
        let missing = try url("missing.png")
        let card = try url("card.png")
        let request = PTLImageRequest(candidates: [missing, card], bucket: .thumbnail)
        _ = try await pipeline.image(for: request)
        #expect((ImageFixtureProtocol.count(forPath: "/missing.png")) == 1)

        let relaunched = ImagePipeline(
            directory: directory,
            winnerStore: ImageChainWinnerStore(defaults: defaults),
            session: session
        )
        _ = try await relaunched.image(for: request)
        #expect((ImageFixtureProtocol.count(forPath: "/missing.png")) == 1)
        #expect((ImageFixtureProtocol.count(forPath: "/card.png")) == 1)
    }

    @Test
    func test_clearCacheForgetsChainWinners() async throws {
        let missing = try url("missing.png")
        let card = try url("card.png")
        let request = PTLImageRequest(candidates: [missing, card], bucket: .thumbnail)
        _ = try await pipeline.image(for: request)
        try await pipeline.clearCache()

        _ = try await pipeline.image(for: request)
        #expect((ImageFixtureProtocol.count(forPath: "/missing.png")) == 2)
    }

    @Test
    func test_oversizedDownloadIsAbortedAndNotCached() async throws {
        let huge = try url("huge.png")
        let warmed = await pipeline.prefetch(.prefetch(url: huge))
        #expect(!warmed)
        let cached = await pipeline.isCached(url: huge)
        #expect(!cached)
        do {
            _ = try await pipeline.image(
                for: PTLImageRequest(url: huge, bucket: .thumbnail)
            )
            Issue.record(Comment(rawValue: "expected responseTooLarge"))
        } catch let error as PTLImagePipelineError {
            #expect(error == .responseTooLarge)
        }
    }

    // MARK: - Winner store

    @Test
    func test_winnerStoreExpiresAfterTTLAndDropsEntry() throws {
        let store = ImageChainWinnerStore(defaults: defaults)
        let chain = [try url("it.png"), try url("en.png")]
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        store.remember(chain[1], for: chain, now: start)
        let fresh = store.winner(
            for: chain, now: start.addingTimeInterval(ImageChainWinnerStore.ttl - 1)
        )
        #expect(fresh == chain[1])
        let expired = store.winner(
            for: chain, now: start.addingTimeInterval(ImageChainWinnerStore.ttl + 1)
        )
        #expect(expired == nil)
        // Dropped, not just ignored: an earlier clock does not revive it.
        #expect((store.winner(for: chain, now: start)) == nil)
    }

    @Test
    func test_winnerStoreSameWinnerDoesNotRefreshTTL() throws {
        let store = ImageChainWinnerStore(defaults: defaults)
        let chain = [try url("it.png"), try url("en.png")]
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        store.remember(chain[1], for: chain, now: start)
        store.remember(
            chain[1], for: chain,
            now: start.addingTimeInterval(ImageChainWinnerStore.ttl - 60)
        )
        let winner = store.winner(
            for: chain, now: start.addingTimeInterval(ImageChainWinnerStore.ttl + 1)
        )
        #expect(winner == nil)
    }

    @Test
    func test_winnerStoreChainIdentityIsExactAndOrdered() throws {
        let store = ImageChainWinnerStore(defaults: defaults)
        let italian = try url("it.png")
        let english = try url("en.png")
        let symbol = try url("symbol.png")
        store.remember(english, for: [italian, english, symbol])
        #expect((store.winner(for: [italian, english, symbol])) == english)
        // Changed or reordered chain (new metadata, language switch)
        // is a different chain and starts unremembered.
        #expect((store.winner(for: [italian, english])) == nil)
        #expect((store.winner(for: [english, italian, symbol])) == nil)
    }

    // MARK: - Branding prefetch

    /// One work unit per set: prefetch stops at the first reachable
    /// candidate, counts the chain once, does not report the dead
    /// localised logo as a failure, and the next pass (cache evicted,
    /// winner remembered) retries only the winner.
    @Test
    func test_brandingPrefetchWalksChainOnceAndRemembersWinner() async throws {
        let stub = ChainPrefetchStub(failing: [try url("it-logo.png")])
        let useCase = ImagePrefetchUseCase(cardRepository: EmptyCardRepository(), pipeline: stub)
        let set = CardSet(
            id: "one", code: "one", name: "One", abbreviation: "ONE", language: .english,
            recordsCount: 1, logoURL: "https://example.com/it-logo.png",
            symbolURL: "https://example.com/symbol.png", seriesID: "test", sortOrder: 0
        )
        // Non-TCGDex URLs: the chain is exactly [logo, symbol].
        let request = ImagePrefetchRequest(sets: [set], kind: .setBranding, maxConcurrent: 2)

        let first = await useCase.execute(request: request, language: .english)
        #expect((first.total) == 1)
        #expect((first.completed) == 1)
        #expect((first.failed) == 0)
        var attempts = await stub.prefetchAttempts
        #expect((attempts.map(\.absoluteString)) == ["https://example.com/it-logo.png", "https://example.com/symbol.png"])

        // Already satisfied: a chain with a cached candidate is skipped.
        let second = await useCase.execute(request: request, language: .english)
        #expect((second.total) == 0)
        #expect((second.failed) == 0)

        // Cache evicted but winner remembered: only the winner is retried.
        await stub.evictCachedKeepingWinners()
        let third = await useCase.execute(request: request, language: .english)
        #expect((third.total) == 1)
        #expect((third.failed) == 0)
        attempts = await stub.prefetchAttempts
        #expect((attempts.count) == 3)
        #expect((attempts.last?.absoluteString) == "https://example.com/symbol.png")
    }

    /// More concurrent downloads than the shared gate allows: the
    /// excess queues in the gate (visible and prefetch mixed) and
    /// every download still lands exactly once — no lost grant, no
    /// duplicate fetch. The limit itself is asserted in
    /// `DownloadConcurrencyGateTests`.
    @Test
    func test_concurrentDownloadsQueueThroughGlobalGate() async throws {
        let gated = ImagePipeline(
            directory: directory,
            winnerStore: ImageChainWinnerStore(defaults: defaults),
            gate: DownloadConcurrencyGate(limit: 2),
            session: session
        )
        let urls = try (0 ..< 8).map { try url("card-\($0).png") }
        let warmed = await withTaskGroup(of: Bool.self) { group in
            for candidate in urls {
                group.addTask { await gated.prefetch(.prefetch(url: candidate)) }
            }
            var results: [Bool] = []
            for await result in group { results.append(result) }
            return results
        }
        #expect((warmed.count) == (urls.count))
        #expect(warmed.allSatisfy { $0 })
        let cached = await gated.cachedURLs(among: urls)
        #expect(cached == Set(urls))
        for candidate in urls {
            #expect((ImageFixtureProtocol.count(forPath: candidate.path)) == 1)
        }
    }

    @Test
    func test_clearCacheEmptiesDiskAndUsage() async throws {
        let card = try url("card.png")
        _ = await pipeline.prefetch(.prefetch(url: card))
        try await pipeline.clearCache()
        let cached = await pipeline.isCached(url: card)
        #expect(!cached)
        let usage = await pipeline.usage()
        #expect(usage == .zero)
    }
}

/// Serves a generated PNG for `/card.png`, 404 for everything else,
/// counting requests per path.
private final class ImageFixtureProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var counts: [String: Int] = [:]

    static func resetCounts() {
        lock.lock()
        defer { lock.unlock() }
        counts = [:]
    }

    static func count(forPath path: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return counts[path] ?? 0
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        Self.lock.lock()
        Self.counts[url.path, default: 0] += 1
        Self.lock.unlock()

        let status: Int
        let body: Data
        if url.path == "/temporary.png" || url.path == "/throttled.png" {
            status = url.path == "/temporary.png" ? 503 : 429
            body = Data()
        } else if url.path == "/huge.png" {
            status = 200
            body = Data(
                repeating: 0x61,
                count: PTLImageDecoder.maximumDownloadBytes + 1
            )
        } else if url.path == "/images/m6a/cards/m6a_151152_49uhte7p.webp" {
            status = url.fragment == nil ? 200 : 400
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 1146), format: format)
            body = renderer.image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 800, height: 573))
                UIColor.blue.setFill()
                context.fill(CGRect(x: 0, y: 573, width: 800, height: 573))
            }.pngData() ?? Data()
        } else if url.path == "/card.png" || url.path.hasPrefix("/card-")
                    || (url.host == "cdn.malie.io" && url.path.hasPrefix("/file/malie-io/tcgl/cards/png/it/me5/")
                        && url.path.hasSuffix("_std.png")) {
            status = 200
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64))
            body = renderer.image { context in
                UIColor.green.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            }.pngData() ?? Data()
        } else {
            status = 404
            body = Data()
        }
        guard let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil, headerFields: nil
        ) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Candidate-level pipeline stub for branding prefetch: configured
/// URLs fail, the rest land in `cached`, winners are remembered.
private actor ChainPrefetchStub: PTLImagePipeline {
    private let failing: Set<URL>
    private var cached: Set<URL> = []
    private var winners: [[URL]: URL] = [:]
    private(set) var prefetchAttempts: [URL] = []

    init(failing: Set<URL>) {
        self.failing = failing
    }

    func evictCachedKeepingWinners() {
        cached.removeAll()
    }

    func image(
        forCandidate _: URL,
        bucket _: PTLImageDisplayBucket,
        priority _: PTLImagePriority
    ) async throws -> UIImage {
        throw PTLImagePipelineError.invalidResponse
    }

    func prefetchCandidate(_ url: URL, priority _: PTLImagePriority) async -> Bool {
        prefetchAttempts.append(url)
        guard !failing.contains(url) else { return false }
        cached.insert(url)
        return true
    }

    func isCached(url: URL) async -> Bool { cached.contains(url) }

    func cachedURLs(among urls: [URL]) async -> Set<URL> { cached.intersection(urls) }

    func usage() async -> PTLImageCacheUsage { .zero }

    func usageBytes(for _: [URL]) async -> Int64 { 0 }

    func clearCache() async throws {
        cached.removeAll()
        winners.removeAll()
    }

    func enforceDiskCap() async {}

    func rememberedWinner(for candidates: [URL]) async -> URL? { winners[candidates] }

    func rememberWinner(_ winner: URL, for candidates: [URL]) async {
        winners[candidates] = winner
    }

    func forgetWinner(for candidates: [URL]) async {
        winners.removeValue(forKey: candidates)
    }
}

/// Branding prefetch never reads cards; the repository is only an
/// init requirement of the use case.
private struct EmptyCardRepository: CardRepository {
    func cards() async throws -> [PokemonCard] { [] }
    func cards(set _: CardSet) async throws -> [PokemonCard] { [] }

    func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard {
        throw URLError(.fileDoesNotExist)
    }

    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] { [] }
    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] { [] }
    func cards(setAbbreviation _: String, collectorNumber _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        []
    }
}
