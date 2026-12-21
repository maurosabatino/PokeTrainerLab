import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Screen-space approximation of printed paper plies, not a decorative rim.
struct CardStockProjection: Equatable {
    let edge: CGSize
    let shadow: CGSize
    let rimStrength: Double

    init(tiltX: Double, tiltY: Double, cardWidth: CGFloat) {
        let x = CardFullscreenTransform.clampedTilt(tiltX) / CardFullscreenTransform.maxTiltDegrees
        let y = CardFullscreenTransform.clampedTilt(tiltY) / CardFullscreenTransform.maxTiltDegrees
        let thickness = min(1.05, max(0.35, cardWidth * 0.003))
        edge = CGSize(width: -y * thickness, height: thickness * (0.25 + 0.75 * x))
        shadow = CGSize(width: y * 8, height: 10 - x * 5)
        rimStrength = 0.08 + 0.12 * min(1, hypot(x, y))
    }
}

/// Pick the camera-facing face without mirroring its artwork. The rotation
/// is animated as one continuous angle, including past the silhouette.
struct CardStockTurnProjection: Equatable {
    let isBack: Bool
    let faceAngle: Double
    let edgeOpacity: Double

    init(angle: Double) {
        let radians = angle * .pi / 180
        let facing = cos(radians)
        isBack = facing < 0
        faceAngle = isBack ? angle - (angle < 0 ? -180 : 180) : angle
        edgeOpacity = max(0, 1 - abs(facing) * 11)
    }

    /// The included scan represents the standard international back only.
    /// Leave other markets, commemorative sets and boxed decks unguessed.
    static func hasKnownBack(setCode: String, language: CardLanguage) -> Bool {
        guard ["en", "it", "fr", "de", "es", "pt"].contains(language.identifier.split(separator: "-").first.map(String.init) ?? "")
        else { return false }
        let modernSet = #"^(?:(?:sv|me)\d+(?:\.\d+[a-z]?)?|30th)$"#
        return setCode.range(of: modernSet, options: .regularExpression) != nil
    }
}

/// One turn angle drives both the face and the visible paper cross-section.
struct SatinCardTurn<Front: View>: View, Animatable {
    var angle: Double
    let pitch: Double
    let stock: CardStockProjection
    let canShowBack: Bool
    @ViewBuilder let front: (Double) -> Front

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let turn = CardStockTurnProjection(angle: angle)
        let outline = RoundedRectangle(cornerRadius: PTLCornerRadius.gridCard)
        return ZStack {
            // The core remains visible while both projected faces are edge-on.
            Capsule()
                .fill(PTLColors.overlayText.opacity(0.38))
                .frame(width: 1.15)
                .padding(.vertical, PTLCornerRadius.gridCard)
                .rotation3DEffect(.degrees(pitch), axis: (x: 1, y: 0, z: 0))
                .opacity(turn.edgeOpacity)
            ZStack {
                front(turn.faceAngle).opacity(turn.isBack ? 0 : 1)
                if canShowBack {
                    Image(.cardBackInternational)
                        .resizable()
                        .scaledToFit()
                        .clipShape(outline)
                        .modifier(CardSatinLight(pitch: pitch, yaw: turn.faceAngle))
                        .opacity(turn.isBack ? 1 : 0)
                }
            }
            .background {
                outline.fill(PTLColors.overlayText.opacity(0.27))
                    .offset(stock.edge)
            }
            .overlay {
                outline.strokeBorder(
                    LinearGradient(
                        colors: [PTLColors.overlayText.opacity(stock.rimStrength), .clear, PTLColors.overlayShadow.opacity(0.36)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.4
                )
            }
            .rotation3DEffect(.degrees(pitch), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
            .rotation3DEffect(.degrees(turn.faceAngle), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
        }
    }
}
