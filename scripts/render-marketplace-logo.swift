import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count == 3 else { fatalError("usage: render-marketplace-logo.swift input output") }
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
guard let image = NSImage(contentsOf: input), image.size.width > 0, image.size.height > 0 else {
    fatalError("Cannot decode original marketplace logo: \(input.lastPathComponent)")
}
let targetWidth = 720
let targetHeight = max(1, Int((image.size.height / image.size.width * Double(targetWidth)).rounded()))
guard targetHeight <= 720,
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: targetWidth, pixelsHigh: targetHeight,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
      ),
      let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fatalError("Logo dimensions invalid")
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.cgContext.clear(CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
image.draw(in: NSRect(x: 0, y: 0, width: targetWidth, height: targetHeight),
           from: .zero, operation: .copy, fraction: 1)
context.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

var minX = targetWidth, minY = targetHeight, maxX = -1, maxY = -1
for y in 0..<targetHeight {
    for x in 0..<targetWidth where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.02 {
        minX = min(minX, x)
        minY = min(minY, y)
        maxX = max(maxX, x)
        maxY = max(maxY, y)
    }
}
guard maxX >= minX, maxY >= minY, let cgImage = bitmap.cgImage,
      let cropped = cgImage.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)),
      let png = NSBitmapImageRep(cgImage: cropped).representation(using: .png, properties: [:]) else {
    fatalError("Original logo rendered empty")
}
try png.write(to: output, options: .atomic)
