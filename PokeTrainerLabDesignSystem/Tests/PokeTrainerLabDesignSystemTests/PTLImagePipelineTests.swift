import PokeTrainerLabDesignSystem
import UIKit
import XCTest

final class PTLImagePipelineTests: XCTestCase {
    private func url(_ path: String) throws -> URL {
        try XCTUnwrap(URL(string: "https://example.com/\(path)"))
    }

    // MARK: - Request

    func test_requestDeduplicatesCandidatesKeepingFirstSeenOrder() throws {
        let first = try url("a.png")
        let second = try url("b.png")
        let request = PTLImageRequest(candidates: [first, second, first, second])
        XCTAssertEqual(request.candidates, [first, second])
        XCTAssertEqual(request.bucket, .thumbnail)
        XCTAssertEqual(request.priority, .visible)
    }

    func test_requestFromNilURLHasNoCandidates() {
        XCTAssertTrue(PTLImageRequest(url: nil).candidates.isEmpty)
    }

    func test_requestTargetSizeDerivesBucket() throws {
        let candidate = try url("card.png")
        XCTAssertEqual(
            PTLImageRequest(url: candidate, targetSize: CGSize(width: 120, height: 168), scale: 3).bucket,
            .thumbnail
        )
        XCTAssertEqual(
            PTLImageRequest(url: candidate, targetSize: CGSize(width: 390, height: 546), scale: 3).bucket,
            .fullscreen
        )
    }

    func test_prefetchRequestStatesPriority() throws {
        let candidate = try url("card.png")
        let request = PTLImageRequest.prefetch(url: candidate)
        XCTAssertEqual(request.candidates, [candidate])
        XCTAssertEqual(request.priority, .prefetch)
        XCTAssertEqual(PTLImagePriority.visible.taskPriority, .userInitiated)
        XCTAssertEqual(PTLImagePriority.prefetch.taskPriority, .background)
    }

    // MARK: - Candidate chain (protocol extension)

    func test_imageFallsBackToNextCandidateInOrder() async throws {
        let missing = try url("missing.png")
        let present = try url("present.png")
        let stub = StubPipeline(failing: [missing])
        let image = try await stub.image(
            for: PTLImageRequest(candidates: [missing, present], bucket: .detail)
        )
        XCTAssertEqual(image.size.width, 4)
        let attempts = await stub.imageAttempts
        XCTAssertEqual(attempts, [missing, present])
        let buckets = await stub.requestedBuckets
        XCTAssertEqual(buckets, [.detail, .detail])
    }

    func test_imageThrowsLastErrorWhenEveryCandidateFails() async throws {
        let first = try url("a.png")
        let second = try url("b.png")
        let stub = StubPipeline(failing: [first, second])
        do {
            _ = try await stub.image(for: PTLImageRequest(candidates: [first, second]))
            XCTFail("Expected the chain to throw")
        } catch let error as PTLImagePipelineError {
            XCTAssertEqual(error, .invalidResponse)
        }
        let attempts = await stub.imageAttempts
        XCTAssertEqual(attempts, [first, second])
    }

    func test_imageWithNoCandidatesThrowsNoCandidates() async {
        let stub = StubPipeline(failing: [])
        do {
            _ = try await stub.image(for: PTLImageRequest(url: nil))
            XCTFail("Expected the chain to throw")
        } catch let error as PTLImagePipelineError {
            XCTAssertEqual(error, .noCandidates)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test_imageChainStopsOnCancellation() async throws {
        let first = try url("a.png")
        let second = try url("b.png")
        let stub = StubPipeline(failing: [first], cancelling: [first])
        do {
            _ = try await stub.image(for: PTLImageRequest(candidates: [first, second]))
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // Expected: the remaining candidate is not tried.
        }
        let attempts = await stub.imageAttempts
        XCTAssertEqual(attempts, [first])
    }

    func test_prefetchWarmsFirstReachableCandidateOnly() async throws {
        let missing = try url("missing.png")
        let present = try url("present.png")
        let stub = StubPipeline(failing: [missing])
        let warmed = await stub.prefetch(.prefetch(candidates: [missing, present]))
        XCTAssertTrue(warmed)
        let attempts = await stub.prefetchAttempts
        XCTAssertEqual(attempts, [missing, present])
    }

    func test_prefetchWithNoCandidatesIsFalse() async {
        let stub = StubPipeline(failing: [])
        let warmed = await stub.prefetch(.prefetch(candidates: []))
        XCTAssertFalse(warmed)
    }

    func test_isCachedRequestChecksAnyCandidate() async throws {
        let missing = try url("missing.png")
        let present = try url("present.png")
        let stub = StubPipeline(failing: [], cached: [present])
        let anyCached = await stub.isCached(PTLImageRequest(candidates: [missing, present]))
        XCTAssertTrue(anyCached)
        let noneCached = await stub.isCached(PTLImageRequest(candidates: [missing]))
        XCTAssertFalse(noneCached)
    }

    // MARK: - Decoder / transient pipeline

    func test_decoderDownsamplesToBucketCap() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 400))
        let data = try XCTUnwrap(
            renderer.image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 800, height: 400))
            }.pngData()
        )
        XCTAssertTrue(PTLImageDecoder.isDecodableImage(data))
        let decoded = try XCTUnwrap(
            PTLImageDecoder.decodedImage(data, maxPixelSize: PTLImageDisplayBucket.thumbnail.maxPixelSize)
        )
        let cgImage = try XCTUnwrap(decoded.cgImage)
        XCTAssertLessThanOrEqual(max(cgImage.width, cgImage.height), 512)
        XCTAssertFalse(PTLImageDecoder.isDecodableImage(Data("not an image".utf8)))
        XCTAssertNil(PTLImageDecoder.decodedImage(Data("not an image".utf8), maxPixelSize: 512))
    }

    func test_transientPipelineRetainsNothing() async throws {
        let pipeline = PTLTransientImagePipeline()
        let candidate = try url("card.png")
        let warmed = await pipeline.prefetch(.prefetch(url: candidate))
        XCTAssertFalse(warmed)
        let cached = await pipeline.isCached(PTLImageRequest(url: candidate))
        XCTAssertFalse(cached)
        let usage = await pipeline.usage()
        XCTAssertEqual(usage, .zero)
    }
}

/// Candidate-level stub: records chain attempts, fails/cancels the
/// configured URLs, serves a 4x4 image for the rest.
private actor StubPipeline: PTLImagePipeline {
    private let failing: Set<URL>
    private let cancelling: Set<URL>
    private let cached: Set<URL>
    private(set) var imageAttempts: [URL] = []
    private(set) var prefetchAttempts: [URL] = []
    private(set) var requestedBuckets: [PTLImageDisplayBucket] = []

    init(failing: Set<URL>, cancelling: Set<URL> = [], cached: Set<URL> = []) {
        self.failing = failing
        self.cancelling = cancelling
        self.cached = cached
    }

    func image(
        forCandidate url: URL,
        bucket: PTLImageDisplayBucket,
        priority _: PTLImagePriority
    ) async throws -> UIImage {
        imageAttempts.append(url)
        requestedBuckets.append(bucket)
        if cancelling.contains(url) { throw CancellationError() }
        if failing.contains(url) { throw PTLImagePipelineError.invalidResponse }
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4))
        return renderer.image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    func prefetchCandidate(_ url: URL, priority _: PTLImagePriority) async -> Bool {
        prefetchAttempts.append(url)
        return !failing.contains(url)
    }

    func isCached(url: URL) async -> Bool { cached.contains(url) }

    func cachedURLs(among urls: [URL]) async -> Set<URL> { cached.intersection(urls) }

    func usage() async -> PTLImageCacheUsage { .zero }

    func usageBytes(for _: [URL]) async -> Int64 { 0 }

    func clearCache() async throws {}

    func enforceDiskCap() async {}
}
