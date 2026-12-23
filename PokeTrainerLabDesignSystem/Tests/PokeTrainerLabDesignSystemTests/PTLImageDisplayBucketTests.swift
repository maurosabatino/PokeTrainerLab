import Foundation
import Testing
import PokeTrainerLabDesignSystem

@Suite(.serialized)
final class PTLImageDisplayBucketTests {
    @Test
    func test_maxPixelSizeIncreasesWithBucket() {
        #expect((PTLImageDisplayBucket.rowThumbnail.maxPixelSize) == 256)
        #expect((PTLImageDisplayBucket.thumbnail.maxPixelSize) == 512)
        #expect((PTLImageDisplayBucket.detail.maxPixelSize) == 1024)
        #expect((PTLImageDisplayBucket.fullscreen.maxPixelSize) == 1600)
        #expect((PTLImageDisplayBucket.rowThumbnail.maxPixelSize) < (PTLImageDisplayBucket.thumbnail.maxPixelSize))
        #expect((PTLImageDisplayBucket.thumbnail.maxPixelSize) < (PTLImageDisplayBucket.detail.maxPixelSize))
        #expect((PTLImageDisplayBucket.detail.maxPixelSize) < (PTLImageDisplayBucket.fullscreen.maxPixelSize))
    }

    @Test
    func test_gridCellTargetSizeIsThumbnail() {
        // 3-column grid card (~120x168pt) at 3x needs the 512 cap.
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 120, height: 168), scale: 3)) == .thumbnail)
    }

    @Test
    func test_rowTargetSizeIsRowThumbnail() {
        // List-row card art (46x64pt) and 72pt Pokedex sprite at 3x
        // stay within the 256 cap: a quarter of the decoded area.
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 46, height: 64), scale: 3)) == .rowThumbnail)
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 72, height: 72), scale: 3)) == .rowThumbnail)
    }

    @Test
    func test_detailHeroTargetSizeIsDetail() {
        // Card-detail hero at its widest theme size (240x336pt) at 3x.
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 240, height: 336), scale: 3)) == .detail)
    }

    @Test
    func test_fullscreenTargetSizeIsFullscreen() {
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 390, height: 546), scale: 3)) == .fullscreen)
    }

    @Test
    func test_bucketBoundariesAreInclusive() {
        // Longest edge exactly at a bucket cap stays in that bucket.
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 256, height: 100), scale: 1)) == .rowThumbnail)
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 257, height: 100), scale: 1)) == .thumbnail)
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 512, height: 100), scale: 1)) == .thumbnail)
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 513, height: 100), scale: 1)) == .detail)
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 1024, height: 100), scale: 1)) == .detail)
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 1025, height: 100), scale: 1)) == .fullscreen)
    }

    @Test
    func test_missingOrDegenerateTargetSizeFallsBackToDetail() {
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: nil, scale: 3)) == .detail)
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: .zero, scale: 3)) == .detail)
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: -10, height: -10), scale: 3)) == .detail)
    }

    @Test
    func test_scaleBelowOneIsClamped() {
        #expect((PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 600, height: 100), scale: 0)) == .detail)
    }

    @Test
    func test_cacheKeySeparatesBucketsForSameURL() throws {
        let url = try #require(URL(string: "https://example.com/card.webp"))
        let keys = PTLImageDisplayBucket.allCases.map { $0.cacheKey(for: url) }
        #expect((Set(keys).count) == (PTLImageDisplayBucket.allCases.count))
        #expect((PTLImageDisplayBucket.thumbnail.cacheKey(for: url)) == (PTLImageDisplayBucket.thumbnail.cacheKey(for: url)))
    }

    @Test
    func test_cacheKeySeparatesURLsWithinBucket() throws {
        let first = try #require(URL(string: "https://example.com/a.webp"))
        let second = try #require(URL(string: "https://example.com/b.webp"))
        #expect((PTLImageDisplayBucket.thumbnail.cacheKey(for: first)) != (PTLImageDisplayBucket.thumbnail.cacheKey(for: second)))
    }

    // MARK: - Prefetch window (slice J)

    @Test
    func test_prefetchWindowWarmsOnlyLookaheadPastAnchor() throws {
        let urls = try (0 ..< 40).map { try #require(URL(string: "https://example.com/\($0).webp")) }
        let window = PTLImagePrefetchWindow.urls(in: urls, after: 5, lookahead: 18)
        #expect(window == Array(urls[6 ..< 24]))
    }

    @Test
    func testPrefetchResolvesOnlyTheBoundedLookahead() {
        var requested = [Int]()
        let result = PTLImagePrefetchWindow.urls(in: Array(0 ..< 20_000), after: 100) { index in
            requested.append(index)
            return URL(string: "https://example.test/\(index)")
        }

        #expect(requested == Array(101 ... 118))
        #expect((result.count) == 18)
    }

    @Test
    func test_prefetchWindowSkipsMissingAndDuplicates() throws {
        let first = try #require(URL(string: "https://example.com/a.webp"))
        let second = try #require(URL(string: "https://example.com/b.webp"))
        let window = PTLImagePrefetchWindow.urls(
            in: [first, nil, first, second, nil], after: 0, lookahead: 18
        )
        #expect(window == [second])
    }

    @Test
    func test_prefetchWindowClampsAtEndAndRejectsStaleAnchor() throws {
        let urls = try (0 ..< 3).map { try #require(URL(string: "https://example.com/\($0).webp")) }
        #expect((PTLImagePrefetchWindow.urls(in: urls, after: 1, lookahead: 18)) == [urls[2]])
        #expect(PTLImagePrefetchWindow.urls(in: urls, after: 2).isEmpty)
        #expect(PTLImagePrefetchWindow.urls(in: urls, after: 99).isEmpty)
        #expect(PTLImagePrefetchWindow.urls(in: urls, after: -1).isEmpty)
        #expect(PTLImagePrefetchWindow.urls(in: [], after: 0).isEmpty)
    }
}
