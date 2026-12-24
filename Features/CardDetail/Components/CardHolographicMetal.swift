import Foundation
import Metal
import SwiftUI
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain

/// Metal holographic shine for the fullscreen card viewer.
///
/// Performance contract: shaders run only on the single fullscreen
/// card (never in grids or list cells), `colorEffect` does no
/// neighbour sampling and the etch `layerEffect` stays within a 2pt
/// offset. All outputs are functions of tilt; no time-driven animation.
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

/// Optical input for the fullscreen face. No time uniform: static cards
/// schedule no animation, and both lighting terms answer tilt only.
struct CardMetalShineContext: Equatable {
    let quality: CardMetalShineQuality
    let uniforms: CardMetalShineUniforms
}

struct CardSatinLight: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pitch: Double
    let yaw: Double

    func body(content: Content) -> some View {
        let scale = CardFullscreenTransform.maxTiltDegrees
        let horizontal = reduceMotion ? 0 : min(1, max(-1, yaw / scale))
        let vertical = reduceMotion ? 0 : min(1, max(-1, pitch / scale))
        content.colorEffect(
            ShaderLibrary.ptlSatinStock(
                .boundingRect,
                .float2(Float(horizontal), Float(vertical))
            ),
            isEnabled: CardMetalShineAvailability.isAvailable
        )
    }
}

/// One aligned front and its optical layers. A missing mask leaves a
/// satin print, never a procedural rainbow or markings on the wrong area.
struct CardFullscreenArtwork: View {
    @Environment(\.appTheme) private var appTheme

    let option: CardFullscreenVariantOption
    let live: CardFullscreenTransform
    let context: CardMetalShineContext

    private var card: PokemonCard { option.card }

    var body: some View {
        VerifiedCardFinishFront(card: CardSummary(card: card), bucket: .fullscreen) { image, images in
            face(image.resizable().scaledToFit(), images: images)
        } fallback: {
            face(plainFront, images: card.images)
        }
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.gridCard))
        .id(option.id)
        .transition(.opacity)
    }

    private func face<Art: View>(_ art: Art, images: CardImages) -> some View {
        ZStack {
            art.modifier(CardSatinLight(pitch: live.tiltXDegrees, yaw: live.tiltYDegrees))
            if let foil = images.foil {
                foilLayer(url: foil, profile: images.opticalProfile)
            }
            if let etch = images.etch {
                etchLayer(url: etch, reverseMask: card.foil?.isReverse == true ? images.foil : nil, profile: images.opticalProfile)
            }
        }
        .compositingGroup()
    }

    private var plainFront: some View {
        CachedAsyncImage(urls: card.images.frontCandidates, bucket: .fullscreen) { phase in
            if case let .success(image) = phase {
                image.resizable().scaledToFit()
            } else {
                appTheme.palette.surfaceMuted
            }
        }
    }

    private func foilLayer(url: URL, profile: String?) -> some View {
        CachedAsyncImage(url: url, bucket: .fullscreen) { phase in
            if case let .success(image) = phase {
                let mask = image.resizable().scaledToFit().luminanceToAlpha()
                if context.quality == .legacy {
                    // Reduced motion still needs a recognizable real finish.
                    // Do not change the legacy response of the etched Ball profiles.
                    let standardLive = ["FlatSilver", "SvHolo", "SwHolo"].contains(profile ?? "")
                    PTLColors.overlayText.opacity(standardLive ? 0.38 : 0.14).mask { mask }
                } else if let profile {
                    mask.colorEffect(ShaderLibrary.ptlLiveFoilMask(
                        .boundingRect,
                        .float2(Float(context.uniforms.tiltX), Float(context.uniforms.tiltY)),
                        .float(Float(max(0.40, context.uniforms.intensity))),
                        .float(Self.opticalMode(profile, patterned: card.foil?.type.hasPrefix("reverse+foil-") == true))
                    ))
                } else {
                    mask.colorEffect(ShaderLibrary.ptlSatinFoilMask(
                        .boundingRect,
                        .float2(Float(context.uniforms.tiltX), Float(context.uniforms.tiltY)),
                        .float(Float(max(0.40, context.uniforms.intensity)))
                    ))
                }
            } else {
                Color.clear
            }
        }
        .blendMode(.screen)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Original Metal approximations of distinct optical families, not
    /// shader binaries or code extracted from the game.
    private static func opticalMode(_ profile: String, patterned: Bool) -> Float {
        if profile == "FlatSilver" && patterned { return 6 }
        return switch profile {
        case "FlatSilver", "Tinsel": 0
        case "SvHolo", "SwHolo": 1
        case "Rainbow", "SvUltra", "SvUltraScodix", "RadiantHolo", "SwSecret", "PikachuFoil": 2
        case "Cosmos", "Celebrations": 3
        case "SunPillar", "SunBeam", "AngledPillars": 4
        case "ClassicFoil": 5
        default: 1
        }
    }

    private func etchLayer(url: URL, reverseMask: URL?, profile: String?) -> some View {
        CachedAsyncImage(url: url, bucket: .fullscreen) { phase in
            if case let .success(image) = phase {
                image.resizable().scaledToFit().layerEffect(
                    ShaderLibrary.ptlEtchRelief(
                        .float2(Float(context.uniforms.tiltX), Float(context.uniforms.tiltY)),
                        .float(Float(max(0.35, context.uniforms.intensity))),
                        .float(reverseMask != nil ? 0.52 : profile == "ClassicFoil" ? 0.30 : 0.14)
                    ),
                    maxSampleOffset: CGSize(width: 2, height: 2),
                    isEnabled: context.quality != .legacy
                )
            } else {
                Color.clear
            }
        }
        .mask {
            if let reverseMask {
                CachedAsyncImage(url: reverseMask, bucket: .fullscreen) { phase in
                    if case let .success(image) = phase {
                        image.resizable().scaledToFit().luminanceToAlpha()
                    } else {
                        Color.clear
                    }
                }
            } else {
                Rectangle()
            }
        }
        .blendMode(.softLight)
        .opacity(context.quality == .legacy ? 0.12 : 0.42)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
