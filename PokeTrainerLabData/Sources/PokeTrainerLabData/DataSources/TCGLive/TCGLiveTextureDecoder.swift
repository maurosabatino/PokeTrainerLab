import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// BC1/BC3 block decoder for the observed Mac bundle texture formats.
/// CPU implementation is shared by iOS and macOS (no GPU capability assumed).
enum TCGLiveTextureDecoder {
    private struct RGB {
        let red: Int
        let green: Int
        let blue: Int

        init(_ value: Int) {
            let red5 = (value >> 11) & 31
            let green6 = (value >> 5) & 63
            let blue5 = value & 31
            red = (red5 << 3) | (red5 >> 2)
            green = (green6 << 2) | (green6 >> 4)
            blue = (blue5 << 3) | (blue5 >> 2)
        }

        init(red: Int, green: Int, blue: Int) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        func mixed(with other: Self, firstWeight: Int, secondWeight: Int) -> Self {
            let total = firstWeight + secondWeight
            return .init(
                red: (firstWeight * red + secondWeight * other.red) / total,
                green: (firstWeight * green + secondWeight * other.green) / total,
                blue: (firstWeight * blue + secondWeight * other.blue) / total
            )
        }
    }

    private struct Block {
        let first: RGB
        let second: RGB
        let third: RGB
        let fourth: RGB
        let fourColors: Bool
        let colorBits: UInt32
        let alphaBits: UInt64
        let alphaFirst: Int
        let alphaSecond: Int
        let hasAlpha: Bool

        init(bytes: UnsafeBufferPointer<UInt8>, offset: Int, hasAlpha: Bool) {
            self.hasAlpha = hasAlpha
            let colorOffset = offset + (hasAlpha ? 8 : 0)
            let first565 = Int(bytes[colorOffset]) | Int(bytes[colorOffset + 1]) << 8
            let second565 = Int(bytes[colorOffset + 2]) | Int(bytes[colorOffset + 3]) << 8
            first = RGB(first565)
            second = RGB(second565)
            fourColors = hasAlpha || first565 > second565
            third = first.mixed(with: second, firstWeight: fourColors ? 2 : 1, secondWeight: 1)
            fourth = fourColors ? first.mixed(with: second, firstWeight: 1, secondWeight: 2) : RGB(0)
            var colors: UInt32 = 0
            for index in 0 ..< 4 {
                colors |= UInt32(bytes[colorOffset + 4 + index]) << (index * 8)
            }
            colorBits = colors
            var alphas: UInt64 = 0
            if hasAlpha {
                for index in 0 ..< 6 {
                    alphas |= UInt64(bytes[offset + 2 + index]) << (index * 8)
                }
            }
            alphaBits = alphas
            alphaFirst = hasAlpha ? Int(bytes[offset]) : 255
            alphaSecond = hasAlpha ? Int(bytes[offset + 1]) : 255
        }

        func color(index: Int) -> RGB {
            switch index {
            case 0: first
            case 1: second
            case 2: third
            default: fourth
            }
        }

        func alpha(pixel: Int, colorIndex: Int) -> Int {
            guard hasAlpha else { return !fourColors && colorIndex == 3 ? 0 : 255 }
            let index = Int((alphaBits >> (pixel * 3)) & 7)
            if index == 0 {
                return alphaFirst
            }
            if index == 1 {
                return alphaSecond
            }
            let step = index - 1
            if alphaFirst > alphaSecond {
                return ((7 - step) * alphaFirst + step * alphaSecond) / 7
            }
            if index == 6 {
                return 0
            }
            if index == 7 {
                return 255
            }
            return ((5 - step) * alphaFirst + step * alphaSecond) / 5
        }

        func write(to output: UnsafeMutableBufferPointer<UInt8>, x: Int, y: Int, width: Int, height: Int) {
            for dy in 0 ..< min(4, height - y) {
                for dx in 0 ..< min(4, width - x) {
                    let pixel = dy * 4 + dx
                    let colorIndex = Int((colorBits >> (pixel * 2)) & 3)
                    let rgb = color(index: colorIndex)
                    // Unity texture rows are bottom-up.
                    let destination = ((height - 1 - y - dy) * width + x + dx) * 4
                    output[destination] = UInt8(rgb.red)
                    output[destination + 1] = UInt8(rgb.green)
                    output[destination + 2] = UInt8(rgb.blue)
                    output[destination + 3] = UInt8(alpha(pixel: pixel, colorIndex: colorIndex))
                }
            }
        }
    }

    static func rgba(_ texture: TCGLiveTexture) throws -> Data {
        let width = texture.width, height = texture.height
        guard width > 0, height > 0, width <= 2048, height <= 2048,
              [10, 12].contains(texture.format) else { throw TCGLiveBundleError.unsupported }
        let hasAlpha = texture.format == 12
        let blockBytes = hasAlpha ? 16 : 8
        let columns = (width + 3) / 4, rows = (height + 3) / 4
        guard texture.bytes.count >= columns * rows * blockBytes else { throw TCGLiveBundleError.malformed }
        var output = Data(count: width * height * 4)
        try output.withUnsafeMutableBytes { raw in
            try texture.bytes.withUnsafeBytes { source in
                let input = source.bindMemory(to: UInt8.self), pixels = raw.bindMemory(to: UInt8.self)
                for row in 0 ..< rows {
                    try Task.checkCancellation()
                    for column in 0 ..< columns {
                        let block = Block(bytes: input, offset: (row * columns + column) * blockBytes, hasAlpha: hasAlpha)
                        block.write(to: pixels, x: column * 4, y: row * 4, width: width, height: height)
                    }
                }
            }
        }
        return output
    }

    /// The official artwork uses a shared square texture atlas. The verified
    /// Malie crop is 733/1024 of the width, centered at the same normalized UV
    /// coordinates for the front and masks. UI rounds corners independently.
    static func png(_ texture: TCGLiveTexture) throws -> Data {
        let pixels = try rgba(texture)
        let width = texture.width, height = texture.height
        guard width == height, let provider = CGDataProvider(data: pixels as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: width * 4,
                  space: space,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              )
        else {
            throw TCGLiveBundleError.unsupported
        }
        let cropWidth = Int((Double(width) * 733 / 1024).rounded())
        let cropOrigin = Int((Double(width) * 145 / 1024).rounded())
        guard let cropped = image.cropping(to: CGRect(x: cropOrigin, y: 0, width: cropWidth, height: height)) else {
            throw TCGLiveBundleError.malformed
        }
        let encoded = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(encoded, UTType.png.identifier as CFString, 1, nil) else {
            throw TCGLiveBundleError.unsupported
        }
        CGImageDestinationAddImage(destination, cropped, nil)
        guard CGImageDestinationFinalize(destination) else { throw TCGLiveBundleError.malformed }
        return encoded as Data
    }
}
