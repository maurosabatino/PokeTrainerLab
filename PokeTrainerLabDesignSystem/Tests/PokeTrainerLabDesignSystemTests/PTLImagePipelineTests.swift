@testable import PokeTrainerLabDesignSystem
import UIKit
import XCTest

final class PTLImagePipelineTests: XCTestCase {
    private func url(_ path: String) throws -> URL {
        try XCTUnwrap(URL(string: "https://example.com/\(path)"))
    }

    // Generated with ffmpeg -f lavfi -i color=c=red:s=64x88:d=0.1
    // -frames:v 1 -c:v libsvtav1 -pix_fmt yuv420p red.avif
    func test_concurrentAVIFDecodesComplete() async throws {
        let data = try XCTUnwrap(Data(base64Encoded: "AAAAIGZ0eXBhdmlmAAAAAGF2aWZtaWYxbWlhZk1BMUIAAAD5bWV0YQAAAAAAAAAvaGRscgAAAAAAAAAAcGljdAAAAAAAAAAAAAAAAFBpY3R1cmVIYW5kbGVyAAAAAA5waXRtAAAAAAABAAAAHmlsb2MAAAAARAAAAQABAAAAAQAAASEAAAAmAAAAKGlpbmYAAAAAAAEAAAAaaW5mZQIAAAAAAQAAYXYwMUNvbG9yAAAAAGppcHJwAAAAS2lwY28AAAAUaXNwZQAAAAAAAABAAAAAWAAAABBwaXhpAAAAAAMICAgAAAAMYXYxQ4EADAAAAAATY29scm5jbHgAAgACAAIAAAAAF2lwbWEAAAAAAAAAAQABBAECgwQAAAAubWRhdAoLAgAABVW/rjV8wCAyFxAAnQEEECCAgAAEAJXR4n6sTwStpHIE"))
        let successes = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<24 {
                group.addTask { await PTLImageDecoder.decode(data, maxPixelSize: 64) != nil }
            }
            var successes = 0
            for await ok in group { if ok { successes += 1 } }
            return successes
        }
        XCTAssertEqual(successes, 24)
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

    // MARK: - Chain-winner memory

    func test_imageRemembersWinnerAndSkipsDeadPrefixNextTime() async throws {
        let missing = try url("missing.png")
        let present = try url("present.png")
        let stub = StubPipeline(failing: [missing])
        let request = PTLImageRequest(candidates: [missing, present])
        _ = try await stub.image(for: request)
        _ = try await stub.image(for: request)
        let attempts = await stub.imageAttempts
        XCTAssertEqual(attempts, [missing, present, present])
        let winner = await stub.rememberedWinner(for: [missing, present])
        XCTAssertEqual(winner, present)
    }

    func test_imageFirstCandidateWinnerIsNotRemembered() async throws {
        let present = try url("present.png")
        let other = try url("other.png")
        let stub = StubPipeline(failing: [])
        _ = try await stub.image(for: PTLImageRequest(candidates: [present, other]))
        let winner = await stub.rememberedWinner(for: [present, other])
        XCTAssertNil(winner)
    }

    func test_imageWinnerFailsDefinitivelyWalksChainAndReplacesWinner() async throws {
        let missing = try url("missing.png")
        let firstWinner = try url("en.png")
        let fallback = try url("symbol.png")
        let stub = StubPipeline(failing: [missing])
        let request = PTLImageRequest(candidates: [missing, firstWinner, fallback])
        _ = try await stub.image(for: request)

        // The remembered winner disappears upstream: the same request
        // walks the remaining chain and remembers the new winner.
        await stub.setFailing([missing, firstWinner])
        _ = try await stub.image(for: request)
        let attempts = await stub.imageAttempts
        XCTAssertEqual(attempts, [missing, firstWinner, firstWinner, missing, fallback])
        let winner = await stub.rememberedWinner(for: request.candidates)
        XCTAssertEqual(winner, fallback)
    }

    func test_imageWinnerAndChainFailDefinitivelyForgetsWinner() async throws {
        let missing = try url("missing.png")
        let present = try url("present.png")
        let stub = StubPipeline(failing: [missing])
        let request = PTLImageRequest(candidates: [missing, present])
        _ = try await stub.image(for: request)

        await stub.setFailing([missing, present])
        do {
            _ = try await stub.image(for: request)
            XCTFail("Expected the chain to throw")
        } catch let error as PTLImagePipelineError {
            XCTAssertEqual(error, .invalidResponse)
        }
        let winner = await stub.rememberedWinner(for: request.candidates)
        XCTAssertNil(winner)
    }

    func test_prefetchRemembersWinnerAndSkipsDeadPrefixNextTime() async throws {
        let missing = try url("missing.png")
        let present = try url("present.png")
        let stub = StubPipeline(failing: [missing])
        let request = PTLImageRequest.prefetch(candidates: [missing, present])
        let firstWarmed = await stub.prefetch(request)
        let secondWarmed = await stub.prefetch(request)
        XCTAssertTrue(firstWarmed)
        XCTAssertTrue(secondWarmed)
        let attempts = await stub.prefetchAttempts
        XCTAssertEqual(attempts, [missing, present, present])
    }

    func test_prefetchFailureKeepsRememberedWinner() async throws {
        let missing = try url("missing.png")
        let present = try url("present.png")
        let stub = StubPipeline(failing: [missing])
        let request = PTLImageRequest.prefetch(candidates: [missing, present])
        _ = await stub.prefetch(request)

        // Everything fails (e.g. offline): prefetch has no error
        // kind, so the winner survives for the next pass.
        await stub.setFailing([missing, present])
        let warmed = await stub.prefetch(request)
        XCTAssertFalse(warmed)
        let winner = await stub.rememberedWinner(for: request.candidates)
        XCTAssertEqual(winner, present)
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

    func test_decoderRejectsOversizedBytesAndDimensions() throws {
        // Byte cap: valid PNG header padded past 12 MB is refused.
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64))
        var padded = try XCTUnwrap(
            renderer.image { context in
                UIColor.green.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            }.pngData()
        )
        padded.append(Data(
            repeating: 0,
            count: PTLImageDecoder.maximumDownloadBytes - padded.count + 1
        ))
        XCTAssertFalse(PTLImageDecoder.isDecodableImage(padded))
        XCTAssertNil(PTLImageDecoder.decodedImage(padded, maxPixelSize: 512))

        // Dimension cap: a header declaring a huge side is refused
        // before decode (decompression bomb), even though the file
        // itself is small.
        let bombSize = CGSize(width: 9_000, height: 10)
        let bomb = UIGraphicsImageRenderer(size: bombSize)
        let bombData = try XCTUnwrap(
            bomb.image { context in
                UIColor.black.setFill()
                context.fill(CGRect(origin: .zero, size: bombSize))
            }.pngData()
        )
        XCTAssertLessThan(bombData.count, PTLImageDecoder.maximumDownloadBytes)
        XCTAssertFalse(PTLImageDecoder.isDecodableImage(bombData))
        XCTAssertNil(PTLImageDecoder.decodedImage(bombData, maxPixelSize: 512))

        // Per-side and total-pixel bounds (pure check, no giant
        // bitmaps materialised in the test).
        XCTAssertTrue(PTLImageDecoder.isBoundedPixelSize(width: 734, height: 1_024))
        XCTAssertFalse(PTLImageDecoder.isBoundedPixelSize(width: 8_193, height: 10))
        XCTAssertFalse(PTLImageDecoder.isBoundedPixelSize(width: 8_000, height: 8_000))
        XCTAssertFalse(PTLImageDecoder.isBoundedPixelSize(width: 0, height: 100))
    }

    func test_imageDownloadRejectsNonHTTPSAndCredentialURLs() {
        XCTAssertFalse(PTLImageDownload.isAllowedImageURL(
            URL(string: "http://example.com/card.png")!
        ))
        XCTAssertFalse(PTLImageDownload.isAllowedImageURL(
            URL(string: "https://user:pass@example.com/card.png")!
        ))
        XCTAssertTrue(PTLImageDownload.isAllowedImageURL(
            URL(string: "https://example.com/card.png")!
        ))
    }
}

/// Candidate-level stub: records chain attempts, fails/cancels the
/// configured URLs, serves a 4x4 image for the rest, and keeps the
/// chain-winner memory in a dictionary keyed by the exact chain.
private actor StubPipeline: PTLImagePipeline {
    private var failing: Set<URL>
    private let cancelling: Set<URL>
    private let cached: Set<URL>
    private var winners: [[URL]: URL] = [:]
    private(set) var imageAttempts: [URL] = []
    private(set) var prefetchAttempts: [URL] = []
    private(set) var requestedBuckets: [PTLImageDisplayBucket] = []

    init(failing: Set<URL>, cancelling: Set<URL> = [], cached: Set<URL> = []) {
        self.failing = failing
        self.cancelling = cancelling
        self.cached = cached
    }

    func setFailing(_ failing: Set<URL>) {
        self.failing = failing
    }

    func rememberedWinner(for candidates: [URL]) async -> URL? {
        winners[candidates]
    }

    func rememberWinner(_ winner: URL, for candidates: [URL]) async {
        winners[candidates] = winner
    }

    func forgetWinner(for candidates: [URL]) async {
        winners.removeValue(forKey: candidates)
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
