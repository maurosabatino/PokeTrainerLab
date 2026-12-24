#!/usr/bin/env swift
// Compare illustration patches independently of card language and framing.
// Usage: swift compare-vintage-artwork.swift reference.png candidate1.png candidate2.png
import CoreGraphics
import Foundation
import ImageIO

func patch(_ url: URL) throws -> [Double] {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { throw CocoaError(.fileReadCorruptFile) }
    // Shared illustration window of early Pocket Monsters/WotC Trainer cards.
    let width = Double(image.width), height = Double(image.height)
    let rect = CGRect(x: 0.11 * width, y: 0.24 * height, width: 0.79 * width, height: 0.31 * height)
    guard let cropped = image.cropping(to: rect.integral) else { throw CocoaError(.fileReadCorruptFile) }
    let side = 32
    var buffer = [UInt8](repeating: 0, count: side * side)
    let decoded = buffer.withUnsafeMutableBytes { data -> Bool in
        guard let ctx = CGContext(data: data.baseAddress, width: side, height: side,
                                  bitsPerComponent: 8, bytesPerRow: side,
                                  space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
        ctx.interpolationQuality = .high
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: side, height: side))
        return true
    }
    guard decoded else { throw CocoaError(.fileReadCorruptFile) }
    let values = buffer.map(Double.init)
    let average = values.reduce(0,+) / Double(values.count)
    let centered = values.map { $0 - average }
    let magnitude = sqrt(centered.reduce(0) { $0 + $1 * $1 })
    guard magnitude > 0 else { throw CocoaError(.fileReadCorruptFile) }
    return centered.map { $0 / magnitude }
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else { fatalError("reference and at least one candidate required") }
let a = try patch(URL(fileURLWithPath: arguments[0]))
var scores: [String: Double] = [:]
for path in arguments.dropFirst() {
    let b = try patch(URL(fileURLWithPath: path))
    scores[URL(fileURLWithPath: path).lastPathComponent] = zip(a,b).reduce(0) { $0 + $1.0 * $1.1 }
}
print(String(data: try JSONSerialization.data(withJSONObject: scores, options: [.sortedKeys]), encoding: .utf8)!)
