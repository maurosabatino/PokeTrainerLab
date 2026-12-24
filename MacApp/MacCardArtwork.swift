import AppKit
import ImageIO
import Metal
import SwiftUI
import PokeTrainerLabData
import PokeTrainerLabDomain

/// Bounded decoded cache and shared verified Live texture resolver.
actor MacArtworkCache {
    private let cache = NSCache<NSString, CGImage>()
    private let gate = DownloadConcurrencyGate(limit: 6)
    private let live = TCGLiveBundleService()

    init() { cache.totalCostLimit = 96 * 1024 * 1024 }

    func image(candidates: [URL], maximumDimension: Int) async -> CGImage? {
        for url in candidates {
            guard !Task.isCancelled else { return nil }
            let key = "\(maximumDimension):\(url.absoluteString)" as NSString
            if let cached = cache.object(forKey: key) { return cached }
            do { try await gate.acquire(priority: .interactive) } catch { return nil }
            let data: Data?
            if TCGLiveMaterialArtwork.isReference(url) {
                data = try? await live.imageData(for: url)
            } else if url.isFileURL {
                data = try? Data(contentsOf: url)
            } else if url.scheme == "https" {
                let pair = try? await URLSession.shared.data(from: url)
                if let pair, let response = pair.1 as? HTTPURLResponse, (200..<300).contains(response.statusCode) {
                    data = pair.0
                } else { data = nil }
            } else { data = nil }
            await gate.release()
            guard let data, !Task.isCancelled, data.count <= 16 * 1024 * 1024,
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

private struct MacArtworkCacheKey: EnvironmentKey {
    static let defaultValue = MacArtworkCache()
}
extension EnvironmentValues {
    var macArtworkCache: MacArtworkCache { get { self[MacArtworkCacheKey.self] } set { self[MacArtworkCacheKey.self] = newValue } }
}

struct MacRemoteArtwork: View {
    let candidates: [URL]
    var maximumDimension = 400
    var placeholder = "photo"
    @Environment(\.macArtworkCache) private var cache
    @State private var bitmap: CGImage?
    @State private var finished = false
    var body: some View {
        Group {
            if let bitmap { Image(decorative: bitmap, scale: 1).resizable().scaledToFit() }
            else if finished { Image(systemName: placeholder).foregroundStyle(.secondary) }
            else { ProgressView().controlSize(.small) }
        }
        .task(id: candidates) {
            bitmap = nil; finished = false
            let result = await cache.image(candidates: candidates, maximumDimension: maximumDimension)
            guard !Task.isCancelled else { return }
            bitmap = result; finished = true
        }
        .accessibilityHidden(true)
    }
}

struct MacCardArtwork: View {
    let images: CardImages
    var maximumDimension = 400
    var body: some View {
        MacRemoteArtwork(candidates: images.frontCandidates, maximumDimension: maximumDimension)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.quaternary)
            .aspectRatio(63 / 88, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct MacCardThumbnail: View {
    let card: CardSummary
    var maximumDimension = 350
    @Environment(\.macArtworkCache) private var cache
    @State private var bitmap: CGImage?
    @State private var finished = false
    var body: some View {
        Group {
            if let bitmap { Image(decorative: bitmap, scale: 1).resizable().scaledToFit() }
            else if finished { Image(systemName: "photo").foregroundStyle(.secondary) }
            else { ProgressView().controlSize(.small) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.quaternary)
        .aspectRatio(63 / 88, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: card) {
            bitmap = nil; finished = false
            let local = [card.images.front].compactMap { $0 }.filter { _ in
                card.images.artworkLanguage == nil || card.images.artworkLanguage == card.language
            }
            var result = await cache.image(candidates: local, maximumDimension: maximumDimension)
            if result == nil, !Task.isCancelled, let front = await MalieFinishArtwork.images(for: card)?.front {
                result = await cache.image(candidates: [front], maximumDimension: maximumDimension)
            }
            if result == nil, !Task.isCancelled, let front = await TCGLiveMaterialArtwork.images(for: card)?.front {
                result = await cache.image(candidates: [front], maximumDimension: maximumDimension)
            }
            if result == nil, !Task.isCancelled {
                result = await cache.image(candidates: card.images.frontCandidates.filter { !local.contains($0) }, maximumDimension: maximumDimension)
            }
            guard !Task.isCancelled else { return }
            bitmap = result; finished = true
        }
        .accessibilityHidden(true)
    }
}

/// One active physical card only. Front and masks are loaded from the same
/// verified source; a failed front must never be combined with unrelated masks.
/// Uses the same Metal shader source as iOS, no timer or animation in grid cells.
struct MacOpticalCard: View {
    let card: CardSummary
    var enabled = true
    @Environment(\.macArtworkCache) private var cache
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var material: Material?
    @State private var tilt: CGPoint = .zero
    @State private var loading = true
    private struct Material {
        let front: CGImage
        let foil: CGImage?
        let etch: CGImage?
        let profile: String?
    }
    private var metal: Bool { Self.metalAvailable && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled }
    private static let metalAvailable = MTLCreateSystemDefaultDevice() != nil
    private var direction: SIMD2<Float> { SIMD2(Float(tilt.x), Float(tilt.y)) }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let material {
                    Image(decorative: material.front, scale: 1).resizable().scaledToFit()
                        .colorEffect(ShaderLibrary.ptlSatinStock(.boundingRect, .float2(direction.x, direction.y)), isEnabled: metal)
                    if enabled, let foil = material.foil {
                        let mask = Image(decorative: foil, scale: 1).resizable().scaledToFit().luminanceToAlpha()
                        if metal, let profile = material.profile {
                            mask.colorEffect(ShaderLibrary.ptlLiveFoilMask(.boundingRect, .float2(direction.x, direction.y),
                                .float(0.58), .float(CardOpticalProfile.mode(profile, patterned: card.foil?.type.hasPrefix("reverse+foil-") == true))))
                                .blendMode(.screen)
                        } else if metal {
                            mask.colorEffect(ShaderLibrary.ptlSatinFoilMask(.boundingRect, .float2(direction.x, direction.y), .float(0.58)))
                                .blendMode(.screen)
                        } else {
                            Color.white.opacity(0.24).mask { mask }.blendMode(.screen)
                        }
                    }
                    if enabled, let etch = material.etch {
                        Image(decorative: etch, scale: 1).resizable().scaledToFit()
                            .layerEffect(ShaderLibrary.ptlEtchRelief(.float2(direction.x, direction.y), .float(0.55), .float(0.22)),
                                         maxSampleOffset: CGSize(width: 2, height: 2), isEnabled: metal)
                            .mask {
                                if card.foil?.isReverse == true, let foil = material.foil {
                                    Image(decorative: foil, scale: 1).resizable().scaledToFit().luminanceToAlpha()
                                } else { Rectangle() }
                            }
                            .blendMode(.softLight).opacity(metal ? 0.42 : 0.12)
                    }
                } else if loading {
                    MacCardArtwork(images: card.images, maximumDimension: 1000)
                } else {
                    MacCardArtwork(images: card.images, maximumDimension: 1000)
                }
            }
            .compositingGroup()
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .rotation3DEffect(.degrees(reduceMotion ? 0 : Double(-tilt.y * 10)), axis: (x: 1, y: 0, z: 0))
            .rotation3DEffect(.degrees(reduceMotion ? 0 : Double(tilt.x * 10)), axis: (x: 0, y: 1, z: 0))
            .shadow(color: .black.opacity(0.18), radius: 16, y: 9)
            .onContinuousHover { phase in
                switch phase {
                case let .active(point):
                    guard !reduceMotion, geo.size.width > 0, geo.size.height > 0 else { return }
                    tilt = CGPoint(x: max(-1, min(1, point.x / geo.size.width * 2 - 1)),
                                   y: max(-1, min(1, point.y / geo.size.height * 2 - 1)))
                case .ended: tilt = .zero
                }
            }
        }
        .aspectRatio(63 / 88, contentMode: .fit)
        .task(id: card) {
            material = nil; tilt = .zero; loading = true
            let plans = [await TCGLiveMaterialArtwork.images(for: card),
                         await MalieFinishArtwork.images(for: card), card.images].compactMap { $0 }
            for plan in plans {
                guard !Task.isCancelled else { return }
                guard let url = plan.front, let front = await cache.image(candidates: [url], maximumDimension: 1200) else { continue }
                async let foil = cache.image(candidates: [plan.foil].compactMap { $0 }, maximumDimension: 1200)
                async let etch = cache.image(candidates: [plan.etch].compactMap { $0 }, maximumDimension: 1200)
                let resolved = await Material(front: front, foil: foil, etch: etch, profile: plan.opticalProfile)
                guard !Task.isCancelled else { return }
                material = resolved; break
            }
            loading = false
        }
    }

}
