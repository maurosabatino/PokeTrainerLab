import AppKit
import ImageIO
import SwiftUI
import PokeTrainerLabDomain

/// Mac-native, bounded decoded-image cache. Only visible cells initiate work.
private actor MacArtworkCache {
    static let shared = MacArtworkCache()
    private let cache = NSCache<NSString, CGImage>()
    private let gate = DownloadConcurrencyGate(limit: 6)

    init() { cache.totalCostLimit = 96 * 1024 * 1024 }

    func image(candidates: [URL], maximumDimension: Int) async -> CGImage? {
        for url in candidates {
            guard !Task.isCancelled else { return nil }
            let key = "\(maximumDimension):\(url.absoluteString)" as NSString
            if let cached = cache.object(forKey: key) { return cached }
            do { try await gate.acquire(priority: .interactive) } catch { return nil }
            let responsePair = try? await URLSession.shared.data(from: url)
            await gate.release()
            guard let (data, response) = responsePair,
                  !Task.isCancelled, data.count <= 16 * 1024 * 1024,
                  (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? false,
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: maximumDimension,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true
                  ] as CFDictionary) else { continue }
            cache.setObject(decoded, forKey: key, cost: decoded.bytesPerRow * decoded.height)
            return decoded
        }
        return nil
    }
}

struct MacCardArtwork: View {
    let images: CardImages
    var maximumDimension = 400
    @State private var bitmap: CGImage?
    @State private var finished = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9).fill(.quaternary)
            if let bitmap {
                Image(decorative: bitmap, scale: 1).resizable().scaledToFit()
            } else if finished {
                Image(systemName: "photo").font(.title2).foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .aspectRatio(63 / 88, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .task(id: images.frontCandidates) {
            bitmap = nil
            finished = false
            let result = await MacArtworkCache.shared.image(candidates: images.frontCandidates, maximumDimension: maximumDimension)
            guard !Task.isCancelled else { return }
            bitmap = result
            finished = true
        }
        .accessibilityHidden(true)
    }
}
