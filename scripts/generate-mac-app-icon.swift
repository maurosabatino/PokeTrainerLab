import AppKit
import CoreGraphics
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let xcassets = root.appendingPathComponent("Resources/Assets.xcassets", isDirectory: true)
let source = xcassets.appendingPathComponent("AppIcon.appiconset/AppIcon.png")
let dest = xcassets.appendingPathComponent("MacAppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
guard let image = NSImage(contentsOf: source) else { fatalError("Missing canonical iOS icon") }
var sourceRect = CGRect(origin: .zero, size: image.size)
guard let cg = image.cgImage(forProposedRect: &sourceRect, context: nil, hints: nil) else { fatalError("Invalid source image") }
var files: [[String: String]] = []
for logical in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = logical * scale
        let color = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                bytesPerRow: pixels * 4, space: color,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let side = CGFloat(pixels)
        let inset = side * 0.083
        let rect = CGRect(x: inset, y: inset + side * 0.008, width: side - inset * 2, height: side - inset * 2)
        let path = CGPath(roundedRect: rect, cornerWidth: rect.width * 0.22, cornerHeight: rect.height * 0.22, transform: nil)
        context.interpolationQuality = .high
        // Native icon footprint with soft shadow; preserve the same artwork.
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -side * 0.017), blur: side * 0.029,
                          color: CGColor(gray: 0, alpha: 0.26))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.addPath(path); context.fillPath()
        context.restoreGState()
        context.addPath(path); context.clip()
        context.draw(cg, in: rect)
        let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
        let name = "icon_\(logical)x\(logical)@\(scale)x.png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: dest.appendingPathComponent(name))
        files.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(logical)x\(logical)"])
    }
}
let contents: [String: Any] = ["images": files, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: dest.appendingPathComponent("Contents.json"))
