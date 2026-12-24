#!/usr/bin/env swift
// Recreate the bundled energy assets from the retained, validated app bundle.
// Usage: swift scripts/restore-energy-assets.swift /path/to/PokeTrainerLab.app Resources/Assets.xcassets
import AppKit
import Foundation

guard CommandLine.arguments.count == 3,
      let source = Bundle(path: CommandLine.arguments[1]) else {
    fatalError("Usage: restore-energy-assets.swift <app-bundle> <asset-catalog>")
}

let destination = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let types = ["colorless", "darkness", "dragon", "fairy", "fighting", "fire",
             "grass", "lightning", "metal", "psychic", "water"]
let side = 192
for type in types {
    let name = "energy-\(type)"
    guard let image = source.image(forResource: NSImage.Name(name)),
          let bitmap = NSBitmapImageRep(
              bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
          ),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        fatalError("Missing or unreadable asset: \(name)")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: side, height: side),
               from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Cannot encode \(name)")
    }
    let folder = destination.appendingPathComponent("\(name).imageset", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try png.write(to: folder.appendingPathComponent("symbol.png"), options: .atomic)
    let manifest: [String: Any] = [
        "images": [["filename": "symbol.png", "idiom": "universal"]],
        "info": ["author": "xcode", "version": 1],
        "properties": ["template-rendering-intent": "original"]
    ]
    let json = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
    try (json + Data([10])).write(to: folder.appendingPathComponent("Contents.json"), options: .atomic)
    print(name)
}
