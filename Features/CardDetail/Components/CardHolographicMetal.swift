import Foundation
import Metal
import SwiftUI
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain

/// Metal holographic shine for the fullscreen card viewer.
///
/// Performance contract: shaders run only on the single fullscreen
/// card (never in grids or list cells), `colorEffect` does no
/// neighbour sampling, the etch `layerEffect` samples within a 2pt
/// offset, and the timeline is capped at 30fps and paused whenever
/// the card is still, the scene is not active, quality is reduced,
/// or Reduce Motion routes to the legacy SwiftUI layers instead.
enum CardMetalShineAvailability {
    /// Checked once: no Metal device means the legacy layer stack.
    static let isAvailable: Bool = MTLCreateSystemDefaultDevice() != nil

    static var currentQuality: CardMetalShineQuality {
        let processInfo = ProcessInfo.processInfo
        let thermal = processInfo.thermalState
        return CardMetalShinePolicy.quality(
            reduceMotion: false,
            metalAvailable: isAvailable,
            lowPowerMode: processInfo.isLowPowerModeEnabled,
            thermalPressure: thermal == .serious || thermal == .critical
        )
    }
}

/// Everything one Metal shine layer needs for a frame. Typed value
/// built by the viewer from the live transform; no closures.
struct CardMetalShineContext: Equatable {
    let quality: CardMetalShineQuality
    let uniforms: CardMetalShineUniforms
    let isAnimated: Bool

    /// Shader time in seconds, wrapped so Float precision stays
    /// fine; a paused timeline renders the deterministic t = 0 frame.
    func shaderTime(at date: Date) -> Double {
        guard isAnimated else { return 0 }
        return date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 600)
    }
}

/// Procedural pattern shine (fallback when no Malie foil layer).
struct CardMetalPatternShineView: View {
    let pattern: CardShinePattern
    let context: CardMetalShineContext

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !context.isAnimated)) { timeline in
            Rectangle()
                .fill(PTLColors.overlayText)
                .colorEffect(
                    ShaderLibrary.ptlHolographicPattern(
                        .boundingRect,
                        .float2(Float(context.uniforms.tiltX), Float(context.uniforms.tiltY)),
                        .float(Float(context.uniforms.intensity)),
                        .float(Float(pattern.shaderIndex)),
                        .float(Float(context.shaderTime(at: timeline.date))),
                        .float(Float(context.quality.shaderQualityValue))
                    )
                )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Iridescence masked by the real Malie foil layer: the image goes
/// through luminanceToAlpha first, so the shader sees the foil mask
/// in the alpha channel and lights only where foil actually is.
struct CardMetalFoilShineView: View {
    let url: URL
    let context: CardMetalShineContext

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !context.isAnimated)) { timeline in
            CachedAsyncImage(url: url, bucket: .fullscreen) { phase in
                if case let .success(image) = phase {
                    image
                        .resizable()
                        .scaledToFit()
                        .luminanceToAlpha()
                        .colorEffect(
                            ShaderLibrary.ptlHolographicFoilMask(
                                .boundingRect,
                                .float2(Float(context.uniforms.tiltX), Float(context.uniforms.tiltY)),
                                .float(Float(context.uniforms.intensity)),
                                .float(Float(context.shaderTime(at: timeline.date))),
                                .float(Float(context.quality.shaderQualityValue))
                            )
                        )
                } else {
                    Color.clear
                }
            }
        }
        .blendMode(.screen)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Tilt-lit relief over the real Malie etching layer. No timeline:
/// the relief answers tilt only, so a still card is a still frame.
struct CardMetalEtchShineView: View {
    let url: URL
    let context: CardMetalShineContext
    let opacity: Double
    var blend: BlendMode = .overlay

    var body: some View {
        CachedAsyncImage(url: url, bucket: .fullscreen) { phase in
            if case let .success(image) = phase {
                image
                    .resizable()
                    .scaledToFit()
                    .layerEffect(
                        ShaderLibrary.ptlEtchRelief(
                            .float2(Float(context.uniforms.tiltX), Float(context.uniforms.tiltY)),
                            .float(Float(context.uniforms.intensity))
                        ),
                        maxSampleOffset: CGSize(width: 2, height: 2)
                    )
            } else {
                Color.clear
            }
        }
        .blendMode(blend)
        .opacity(opacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One aligned front and its optical layers. Keeps rendering policy out
/// of the viewer, which only handles navigation and gestures.
struct CardFullscreenArtwork: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let option: CardFullscreenVariantOption
    let live: CardFullscreenTransform
    let cardSize: CGSize
    let context: CardMetalShineContext

    private var card: PokemonCard { option.card }

    var body: some View {
        Group {
            if let artwork = option.malieBallArtwork, let front = artwork.front {
                CachedAsyncImage(url: front, bucket: .fullscreen) { phase in
                    if case let .success(image) = phase {
                        ZStack {
                            image.resizable().scaledToFit()
                            shineLayers(live: live, cardSize: cardSize, images: artwork, verifiedBall: true)
                        }
                        .compositingGroup()
                    } else {
                        plainCardFront
                    }
                }
                .id(front)
            } else {
                ZStack {
                    plainCardFront
                    shineLayers(live: live, cardSize: cardSize, images: card.images, verifiedBall: false)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.gridCard))
        .shadow(color: PTLColors.overlayShadow, radius: 24, y: 12)
        .id(option.id)
        .transition(.opacity)
    }

    private var plainCardFront: some View {
        CachedAsyncImage(url: card.images.front, bucket: .fullscreen) { phase in
            if case let .success(image) = phase {
                image.resizable().scaledToFit()
            } else {
                appTheme.palette.surfaceMuted
            }
        }
    }

    /// The pattern is never guessed from a set, and no synthetic ball marks
    /// are shown if this specific printing has no verified texture.
    @ViewBuilder
    private func shineLayers(live: CardFullscreenTransform, cardSize: CGSize, images: CardImages, verifiedBall: Bool) -> some View {
        if context.quality == .legacy {
            if images.foil == nil, !hasBallPattern {
                shineLayer(live: live, cardSize: cardSize)
            }
            foilMaskLayer(live: live, url: images.foil)
            if verifiedBall, let etch = images.etch {
                StaticCardEtchPreview(url: etch, bucket: .fullscreen)
            } else {
                etchLayer(live: live, url: images.etch)
            }
        } else {
            metalShineLayers(live: live, images: images, verifiedBall: verifiedBall)
        }
    }

    private var hasBallPattern: Bool { card.foil?.ballPattern != nil }

    @ViewBuilder
    private func metalShineLayers(live: CardFullscreenTransform, images: CardImages, verifiedBall: Bool) -> some View {
        if context.uniforms.intensity > 0, images.foil == nil, !hasBallPattern {
            CardMetalPatternShineView(pattern: option.shinePattern, context: context)
                .blendMode(.screen)
        }
        if let foilURL = images.foil, option.shinePattern != .none {
            CardMetalFoilShineView(url: foilURL, context: context)
        }
        if let etchURL = images.etch {
            let shine = live.shineOpacity(pattern: .etchedFullArt, reduceMotion: false)
            CardMetalEtchShineView(
                url: etchURL,
                context: context,
                opacity: verifiedBall ? 0.35 + shine * 0.35 : 0.18 + shine * 0.6,
                blend: verifiedBall ? .softLight : .overlay
            )
        }
    }

    /// Procedural pattern per printing type (legacy fallback). Masks are geometric
    /// approximations (TCGDex ships no artwork/foil mask): artwork
    /// window for holo/cosmos, frame band for reverse, seal corner
    /// for stamps, full-card texture for etched/ice patterns.
    @ViewBuilder
    private func shineLayer(live: CardFullscreenTransform, cardSize: CGSize) -> some View {
        let pattern = option.shinePattern
        let opacity = live.shineOpacity(pattern: pattern, reduceMotion: reduceMotion)
        // Real Malie foil layer replaces the procedural pattern;
        // etch-only cards keep procedural shine under the etching.
        if opacity > 0 {
            patternView(pattern, live: live, cardSize: cardSize)
                .blendMode(.screen)
                .opacity(opacity)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func patternView(
        _ pattern: CardShinePattern,
        live: CardFullscreenTransform,
        cardSize: CGSize
    ) -> some View {
        switch pattern {
        case .none, .pokeBall, .masterBall:
            Color.clear
        case .subtleSheen:
            sheenGradient(live: live, colors: [Color.clear, PTLColors.overlayText.opacity(0.55), Color.clear])
        case .holoArtwork:
            sheenGradient(live: live, colors: PTLColors.holoIridescence)
                .mask { artworkWindowMask(cardSize: cardSize) }
        case .reverseFrame:
            sheenGradient(live: live, colors: PTLColors.holoIridescence)
                .mask { frameMask(cardSize: cardSize) }
        case .cosmos:
            ZStack {
                sheenGradient(live: live, colors: PTLColors.holoIridescence)
                starField(cardSize: cardSize)
            }
            .mask { artworkWindowMask(cardSize: cardSize) }
        case .crackedIce:
            ZStack {
                sheenGradient(live: live, colors: PTLColors.holoIridescence)
                shardLines(cardSize: cardSize)
            }
        case .stampSeal:
            stampSeal(cardSize: cardSize)
        case .etchedFullArt:
            ZStack {
                sheenGradient(live: live, colors: PTLColors.holoIridescence)
                etchedLines(cardSize: cardSize)
            }
        }
    }

    private func sheenGradient(live: CardFullscreenTransform, colors: [Color]) -> LinearGradient {
        let shift = reduceMotion ? 0 : live.tiltYDegrees / CardFullscreenTransform.maxTiltDegrees
        return LinearGradient(
            colors: colors,
            startPoint: UnitPoint(x: 0.5 + shift * 0.6 - 0.7, y: 0),
            endPoint: UnitPoint(x: 0.5 + shift * 0.6 + 0.7, y: 1)
        )
    }

    /// Approximate Pokémon artwork window (trainer/energy layouts
    /// differ; declared approximation, no source mask exists).
    private func artworkWindowMask(cardSize: CGSize) -> some View {
        RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
            .frame(width: cardSize.width * 0.84, height: cardSize.height * 0.42)
            .position(x: cardSize.width / 2, y: cardSize.height * 0.32)
    }

    /// Everything except the artwork window: frame, name and text
    /// area where reverse holo actually shines.
    private func frameMask(cardSize: CGSize) -> some View {
        ZStack {
            Rectangle()
            artworkWindowMask(cardSize: cardSize)
                .blendMode(.destinationOut)
        }
        .compositingGroup()
    }

    private func starField(cardSize: CGSize) -> some View {
        Canvas { context, size in
            let points = CardShinePatternMapper.patternPoints(count: 90, seed: 151)
            for (index, point) in points.enumerated() {
                let radius = index % 7 == 0 ? 2.2 : 1.1
                let rect = CGRect(
                    x: point.x * size.width - radius,
                    y: point.y * size.height - radius,
                    width: radius * 2,
                    height: radius * 2
                )
                context.fill(Path(ellipseIn: rect), with: .color(PTLColors.overlayText))
            }
        }
        .frame(width: cardSize.width, height: cardSize.height)
    }

    private func shardLines(cardSize: CGSize) -> some View {
        Canvas { context, size in
            let points = CardShinePatternMapper.patternPoints(count: 26, seed: 88)
            var path = Path()
            for index in points.indices {
                let point = points[index]
                let next = points[(index + 5) % points.count]
                path.move(to: CGPoint(x: point.x * size.width, y: point.y * size.height))
                path.addLine(to: CGPoint(x: next.x * size.width, y: next.y * size.height))
            }
            context.stroke(path, with: .color(PTLColors.overlayText.opacity(0.8)), lineWidth: 1)
        }
        .frame(width: cardSize.width, height: cardSize.height)
    }

    private func stampSeal(cardSize: CGSize) -> some View {
        let diameter = cardSize.width * 0.34
        return ZStack {
            Circle()
                .stroke(PTLColors.holoIridescence[3], lineWidth: 2)
            Circle()
                .stroke(PTLColors.overlayText.opacity(0.8), lineWidth: 1)
                .padding(diameter * 0.12)
            Image(systemName: "seal.fill")
                .font(.system(size: diameter * 0.42))
                .foregroundStyle(PTLColors.overlayText.opacity(0.85))
        }
        .frame(width: diameter, height: diameter)
        .position(x: cardSize.width * 0.78, y: cardSize.height * 0.62)
    }

    private func etchedLines(cardSize: CGSize) -> some View {
        Canvas { context, size in
            var path = Path()
            var offset = -size.height
            while offset < size.width {
                path.move(to: CGPoint(x: offset, y: size.height))
                path.addLine(to: CGPoint(x: offset + size.height, y: 0))
                offset += 7
            }
            context.stroke(path, with: .color(PTLColors.overlayText.opacity(0.35)), lineWidth: 0.7)
        }
        .frame(width: cardSize.width, height: cardSize.height)
    }

    /// Real Malie TCGL foil layer when present: iridescence only
    /// through the layer mask, gradient shift + opacity tied to
    /// tilt, loaded via CachedAsyncImage fullscreen bucket.
    @ViewBuilder
    private func foilMaskLayer(live: CardFullscreenTransform, url: URL?) -> some View {
        if let foilURL = url, option.shinePattern != .none {
            sheenGradient(live: live, colors: PTLColors.holoIridescence)
            .mask {
                CachedAsyncImage(url: foilURL, bucket: .fullscreen) { phase in
                    if case let .success(image) = phase {
                        image.resizable().scaledToFit().luminanceToAlpha()
                    } else {
                        Color.clear
                    }
                }
            }
            .blendMode(.screen)
            .opacity(live.shineOpacity(pattern: option.shinePattern, reduceMotion: reduceMotion))
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func etchLayer(live: CardFullscreenTransform, url: URL?) -> some View {
        if let etchURL = url {
            CachedAsyncImage(url: etchURL, bucket: .fullscreen) { phase in
                if case let .success(image) = phase {
                    image.resizable().scaledToFit()
                } else {
                    Color.clear
                }
            }
            .blendMode(.overlay)
            .opacity(0.18 + live.shineOpacity(pattern: .etchedFullArt, reduceMotion: reduceMotion) * 0.6)
            .allowsHitTesting(false)
        }
    }
}
