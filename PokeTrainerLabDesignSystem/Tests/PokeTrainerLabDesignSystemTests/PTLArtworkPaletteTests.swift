import CoreGraphics
import XCTest
@testable import PokeTrainerLabDesignSystem

final class PTLArtworkPaletteTests: XCTestCase {
    func testArtworkHuesStayDistinctAndDarkEnoughForChrome() throws {
        let side = 8
        let pixels: [UInt8] = (0..<side).flatMap { row -> [UInt8] in
            Array(repeating: row < side / 2 ? [255, 25, 16, 255] : [16, 70, 255, 255], count: side).flatMap { $0 }
        }
        let palette = try XCTUnwrap(PTLArtworkPalette.fromRGBA(pixels, side: side))
        XCTAssertGreaterThan(palette.top.red, palette.top.blue)
        XCTAssertGreaterThan(palette.bottom.blue, palette.bottom.red)
        for channel in [palette.top.red, palette.top.green, palette.top.blue,
                        palette.bottom.red, palette.bottom.green, palette.bottom.blue] {
            XCTAssertGreaterThanOrEqual(channel, 0)
            XCTAssertLessThanOrEqual(channel, 0.375)
        }
    }

    func testNoOpaquePixelsOrInvalidBufferReturnsNil() {
        XCTAssertNil(PTLArtworkPalette.fromRGBA(Array(repeating: 0, count: 8 * 8 * 4), side: 8))
        XCTAssertNil(PTLArtworkPalette.fromRGBA([255], side: 8))
    }

    func testCGImageSamplingPreservesChannelOrder() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8,
                                              bytesPerRow: 8 * 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.9, green: 0.1, blue: 0.05, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let palette = try XCTUnwrap(PTLArtworkPalette.sample(try XCTUnwrap(context.makeImage())))
        XCTAssertGreaterThan(palette.top.red, palette.top.blue)
        XCTAssertGreaterThan(palette.bottom.red, palette.bottom.green)
    }

}
