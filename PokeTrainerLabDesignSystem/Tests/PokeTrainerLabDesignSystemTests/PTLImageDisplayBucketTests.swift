import XCTest
import PokeTrainerLabDesignSystem

final class PTLImageDisplayBucketTests: XCTestCase {
    func test_maxPixelSizeIncreasesWithBucket() {
        XCTAssertEqual(PTLImageDisplayBucket.thumbnail.maxPixelSize, 512)
        XCTAssertEqual(PTLImageDisplayBucket.detail.maxPixelSize, 1024)
        XCTAssertEqual(PTLImageDisplayBucket.fullscreen.maxPixelSize, 1600)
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
        // 3-column grid card (~120x168pt) and 72pt Pokedex sprite at 3x.
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 120, height: 168), scale: 3),
            .thumbnail
        )
        XCTAssertEqual(
            PTLImageDisplayBucket.bucket(forTargetSize: CGSize(width: 72, height: 72), scale: 3),
            .thumbnail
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
}
