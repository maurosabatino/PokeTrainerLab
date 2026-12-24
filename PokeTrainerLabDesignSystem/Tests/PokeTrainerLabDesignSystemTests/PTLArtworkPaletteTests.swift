import CoreGraphics
import Foundation
import Testing
@testable import PokeTrainerLabDesignSystem

@Suite(.serialized)
final class PTLArtworkPaletteTests {
    @Test
    func testArtworkHuesStayDistinctAndDarkEnoughForChrome() throws {
        let side = 8
        let pixels: [UInt8] = (0..<side).flatMap { row -> [UInt8] in
            Array(repeating: row < side / 2 ? [255, 25, 16, 255] : [16, 70, 255, 255], count: side).flatMap { $0 }
        }
        let palette = try #require(PTLArtworkPalette.fromRGBA(pixels, side: side))
        #expect((palette.top.red) > (palette.top.blue))
        #expect((palette.bottom.blue) > (palette.bottom.red))
        for channel in [palette.top.red, palette.top.green, palette.top.blue,
                        palette.bottom.red, palette.bottom.green, palette.bottom.blue] {
            #expect(channel >= 0)
            #expect(channel <= 0.375)
        }
    }

    @Test
    func testNoOpaquePixelsOrInvalidBufferReturnsNil() {
        #expect((PTLArtworkPalette.fromRGBA(Array(repeating: 0, count: 8 * 8 * 4), side: 8)) == nil)
        #expect((PTLArtworkPalette.fromRGBA([255], side: 8)) == nil)
    }

    @Test
    func testCGImageSamplingPreservesChannelOrder() throws {
        let context = try #require(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8,
                                             bytesPerRow: 8 * 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.9, green: 0.1, blue: 0.05, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let image = try #require(context.makeImage())
        let palette = try #require(PTLArtworkPalette.sample(image))
        #expect((palette.top.red) > (palette.top.blue))
        #expect((palette.bottom.red) > (palette.bottom.green))
    }

}
