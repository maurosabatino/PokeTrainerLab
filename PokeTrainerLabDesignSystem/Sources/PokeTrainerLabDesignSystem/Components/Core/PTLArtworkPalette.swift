import CoreGraphics
import Foundation

/// A tiny, platform-neutral artwork sample: no GPU blur, full-size decode,
/// or animation-time work. The two hues are deliberately dark for white chrome.
public struct PTLArtworkPalette: Equatable, Sendable {
    public struct RGB: Equatable, Sendable {
        public let red: Double
        public let green: Double
        public let blue: Double
    }

    public let top: RGB
    public let bottom: RGB

    public static func sample(_ image: CGImage) -> Self? {
        let size = 16
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: size, height: size,
                                          bitsPerComponent: 8, bytesPerRow: size * 4,
                                          space: colorSpace,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                            CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
            return true
        }
        guard drawn else { return nil }
        return fromRGBA(pixels, side: size)
    }

    static func fromRGBA(_ pixels: [UInt8], side: Int) -> Self? {
        guard (4...64).contains(side), pixels.count == side * side * 4 else { return nil }
        // Sample inside the border, weighting chroma instead of letting the
        // pale card frame entirely determine the background.
        func hue(rows: Range<Int>) -> RGB? {
            var sums = [0.0, 0.0, 0.0]
            var weight = 0.0
            for row in rows {
                for column in 1..<(side - 1) {
                    let offset = (row * side + column) * 4
                    let alpha = Double(pixels[offset + 3]) / 255
                    guard alpha >= 0.5 else { continue }
                    let rgb = (0..<3).map { min(1, Double(pixels[offset + $0]) / (255 * alpha)) }
                    let high = rgb.max() ?? 0
                    let low = rgb.min() ?? 0
                    let chroma = high - low
                    let importance = alpha * (0.08 + chroma * 3) * (0.2 + high)
                    for component in 0..<3 { sums[component] += rgb[component] * importance }
                    weight += importance
                }
            }
            guard weight > 0 else { return nil }
            let average = sums.map { $0 / weight }
            let peak = max(0.001, average.max() ?? 0)
            let shaded = average.map { 0.035 + ($0 / peak) * min(0.34, peak * 0.45) }
            return RGB(red: shaded[0], green: shaded[1], blue: shaded[2])
        }
        let upper = hue(rows: 1..<(side / 2))
        let lower = hue(rows: (side / 2)..<(side - 1))
        guard let top = upper ?? lower, let bottom = lower ?? upper else { return nil }
        return Self(top: top, bottom: bottom)
    }
}
