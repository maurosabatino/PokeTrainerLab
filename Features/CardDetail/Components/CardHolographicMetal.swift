import Foundation
import Metal
import SwiftUI
import PokeTrainerLabDesignSystem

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
            }
        }
        .blendMode(.overlay)
        .opacity(opacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
