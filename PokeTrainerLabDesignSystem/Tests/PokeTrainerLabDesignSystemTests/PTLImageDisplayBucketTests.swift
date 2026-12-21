import XCTest
import PokeTrainerLabDesignSystem

final class PTLImageDisplayBucketTests: XCTestCase {
    func test_maxPixelSizeIncreasesWithBucket() {
        XCTAssertEqual(PTLImageDisplayBucket.rowThumbnail.maxPixelSize, 256)
        XCTAssertEqual(PTLImageDisplayBucket.thumbnail.maxPixelSize, 512)
        XCTAssertEqual(PTLImageDisplayBucket.detail.maxPixelSize, 1024)
        XCTAssertEqual(PTLImageDisplayBucket.fullscreen.maxPixelSize, 1600)
        XCTAssertLessThan(
            PTLImageDisplayBucket.rowThumbnail.maxPixelSize,
            PTLImageDisplayBucket.thumbnail.maxPixelSize
        )
        XCTAssertLessThan(
            PTLImageDisplayBucket.thumbnail.maxPixelSize,
            PTLImageDisplayBucket.detail.maxPixelSize
        )
        XCTAssertLessThan(
            PTLImageDisplayBucket.detail.maxPixelSize,
            PTLImageDisplayBucket.fullscreen.maxPixelSize
        )
    }

    func test_gridCellTargetSizeIsThumbnail() {
        // 3-column grid card (~120x168pt) at 3x needs the 512 cap.
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 120, height: 168), scale: 3),
            .thumbnail
        )
    }

    func test_rowTargetSizeIsRowThumbnail() {
        // List-row card art (46x64pt) and 72pt Pokedex sprite at 3x
        // stay within the 256 cap: a quarter of the decoded area.
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 46, height: 64), scale: 3),
            .rowThumbnail
        )
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 72, height: 72), scale: 3),
            .rowThumbnail
        )
    }

    func test_detailHeroTargetSizeIsDetail() {
        // Card-detail hero at its widest theme size (240x336pt) at 3x.
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 240, height: 336), scale: 3),
            .detail
        )
    }

    func test_fullscreenTargetSizeIsFullscreen() {
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 390, height: 546), scale: 3),
            .fullscreen
        )
    }

    func test_bucketBoundariesAreInclusive() {
        // Longest edge exactly at a bucket cap stays in that bucket.
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 256, height: 100), scale: 1),
            .rowThumbnail
        )
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 257, height: 100), scale: 1),
            .thumbnail
        )
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 512, height: 100), scale: 1),
            .thumbnail
        )
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 513, height: 100), scale: 1),
            .detail
        )
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 1024, height: 100), scale: 1),
            .detail
        )
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 1025, height: 100), scale: 1),
            .fullscreen
        )
    }

    func test_missingOrDegenerateTargetSizeFallsBackToDetail() {
        XCTAssertEqual(PTLImageDisplayBucket.bucket(forTargetSize: nil, scale: 3), .detail)
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: .zero, scale: 3),
            .detail
        )
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: -10, height: -10), scale: 3),
            .detail
        )
    }

    func test_scaleBelowOneIsClamped() {
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 600, height: 100), scale: 0),
            .detail
        )
    }

    func test_cacheKeySeparatesBucketsForSameURL() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/card.webp"))
        let keys = PTLImageDisplayBucket.allCases.map { $0.cacheKey(for: url) }
        XCTAssertEqual(Set(keys).count, PTLImageDisplayBucket.allCases.count)
        XCTAssertEqual(
            PTLImageDisplayBucket.thumbnail.cacheKey(for: url),
            PTLImageDisplayBucket.thumbnail.cacheKey(for: url)
        )
    }

    func test_cacheKeySeparatesURLsWithinBucket() throws {
        let first = try XCTUnwrap(URL(string: "https://example.com/a.webp"))
        let second = try XCTUnwrap(URL(string: "https://example.com/b.webp"))
        XCTAssertNotEqual(
            PTLImageDisplayBucket.thumbnail.cacheKey(for: first),
            PTLImageDisplayBucket.thumbnail.cacheKey(for: second)
        )
    }

    // MARK: - Prefetch window (slice J)

    func test_prefetchWindowWarmsOnlyLookaheadPastAnchor() throws {
        let urls = try (0 ..< 40).map { try XCTUnwrap(URL(string: "https://example.com/\($0).webp")) }
        let window = PTLImagePrefetchWindow.urls(in: urls, after: 5, lookahead: 18)
        XCTAssertEqual(window, Array(urls[6 ..< 24]))
    }

    func testPrefetchResolvesOnlyTheBoundedLookahead() {
        var requested = [Int]()
        let result = PTLImagePrefetchWindow.urls(in: Array(0 ..< 20_000), after: 100) { index in
            requested.append(index)
            return URL(string: "https://example.test/\(index)")
        }

        XCTAssertEqual(requested, Array(101 ... 118))
        XCTAssertEqual(result.count, 18)
    }

    func test_prefetchWindowSkipsMissingAndDuplicates() throws {
        let first = try XCTUnwrap(URL(string: "https://example.com/a.webp"))
        let second = try XCTUnwrap(URL(string: "https://example.com/b.webp"))
        let window = PTLImagePrefetchWindow.urls(
            in: [first, nil, first, second, nil], after: 0, lookahead: 18
        )
        XCTAssertEqual(window, [second])
    }

    func test_prefetchWindowClampsAtEndAndRejectsStaleAnchor() throws {
        let urls = try (0 ..< 3).map { try XCTUnwrap(URL(string: "https://example.com/\($0).webp")) }
        XCTAssertEqual(
            PTLImagePrefetchWindow.urls(in: urls, after: 1, lookahead: 18),
            [urls[2]]
        )
        XCTAssertTrue(PTLImagePrefetchWindow.urls(in: urls, after: 2).isEmpty)
        XCTAssertTrue(PTLImagePrefetchWindow.urls(in: urls, after: 99).isEmpty)
        XCTAssertTrue(PTLImagePrefetchWindow.urls(in: urls, after: -1).isEmpty)
        XCTAssertTrue(PTLImagePrefetchWindow.urls(in: [], after: 0).isEmpty)
    }
}
