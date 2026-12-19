import PokeTrainerLabDesignSystem
import UIKit
import XCTest
@testable import PokeTrainerLab

/// The disk-backed pipeline behind `PTLImagePipeline`: candidate
/// fallback, disk-only prefetch, download coalescing and cache
/// accounting, against a stubbed `URLSession` (no live network).
final class ImagePipelineTests: XCTestCase {
    private var directory: URL!
    private var session: URLSession!
    private var pipeline: ImagePipeline!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ImagePipelineTests-\(UUID().uuidString)", isDirectory: true)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ImageFixtureProtocol.self]
        session = URLSession(configuration: config)
        pipeline = ImagePipeline(directory: directory, session: session)
        ImageFixtureProtocol.resetCounts()
    }

    override func tearDownWithError() throws {
        session.invalidateAndCancel()
        try? FileManager.default.removeItem(at: directory)
    }

    private func url(_ path: String) throws -> URL {
        try XCTUnwrap(URL(string: "https://example.com/\(path)"))
    }

    func test_imageFallsBackAcrossCandidatesAndCachesWinner() async throws {
        let missing = try url("missing.png")
        let card = try url("card.png")
        let image = try await pipeline.image(
            for: PTLImageRequest(candidates: [missing, card], bucket: .thumbnail)
        )
        XCTAssertGreaterThan(image.size.width, 0)
        let cardCached = await pipeline.isCached(url: card)
        XCTAssertTrue(cardCached)
        let missingCached = await pipeline.isCached(url: missing)
        XCTAssertFalse(missingCached)

        // Second load is served without another download.
        _ = try await pipeline.image(for: PTLImageRequest(url: card, bucket: .detail))
        XCTAssertEqual(ImageFixtureProtocol.count(forPath: "/card.png"), 1)
        XCTAssertEqual(ImageFixtureProtocol.count(forPath: "/missing.png"), 1)
    }

    func test_prefetchIsDiskOnlyAndReportsUsage() async throws {
        let card = try url("card.png")
        let warmed = await pipeline.prefetch(.prefetch(url: card))
        XCTAssertTrue(warmed)
        let cached = await pipeline.cachedURLs(among: [card, try url("missing.png")])
        XCTAssertEqual(cached, [card])

        let usage = await pipeline.usage()
        XCTAssertEqual(usage.fileCount, 1)
        XCTAssertGreaterThan(usage.totalBytes, 0)
        let cardBytes = await pipeline.usageBytes(for: [card, card])
        XCTAssertEqual(cardBytes, usage.totalBytes)

        // Already on disk: prefetching again does not re-download.
        let warmedAgain = await pipeline.prefetch(.prefetch(url: card))
        XCTAssertTrue(warmedAgain)
        XCTAssertEqual(ImageFixtureProtocol.count(forPath: "/card.png"), 1)
    }

    func test_prefetchFailureIsNotCached() async throws {
        let missing = try url("missing.png")
        let warmed = await pipeline.prefetch(.prefetch(url: missing))
        XCTAssertFalse(warmed)
        let cached = await pipeline.isCached(url: missing)
        XCTAssertFalse(cached)
    }

    func test_concurrentRequestsForSameURLShareOneDownload() async throws {
        let card = try url("card.png")
        async let first = pipeline.image(for: PTLImageRequest(url: card, bucket: .thumbnail))
        async let second = pipeline.image(for: PTLImageRequest(url: card, bucket: .detail))
        _ = try await (first, second)
        XCTAssertEqual(ImageFixtureProtocol.count(forPath: "/card.png"), 1)
    }

    func test_clearCacheEmptiesDiskAndUsage() async throws {
        let card = try url("card.png")
        _ = await pipeline.prefetch(.prefetch(url: card))
        try await pipeline.clearCache()
        let cached = await pipeline.isCached(url: card)
        XCTAssertFalse(cached)
        let usage = await pipeline.usage()
        XCTAssertEqual(usage, .zero)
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
        if url.path == "/card.png" {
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
