import CoreGraphics
import Foundation
import PokeTrainerLabDomain

/// How much holographic shine a printing earns in the fullscreen viewer.
///
/// Eligibility comes from the real variant data (`variants_detailed`
/// expanded into `CardFoil` slugs such as `reverse+stamp-…` or
/// `holo+foil-…`): only reverse/holo finishes shine, stamped or
/// otherwise decorated normal printings get a whisper, plain Regular
/// gets none.
enum CardShineKind: Equatable, Sendable {
    case none
    case subtle
    case holographic

    static func kind(for foil: CardFoil?) -> CardShineKind {
        guard let foil else { return .none }
        if foil.isReverse { return .holographic }
        let components = foil.type.lowercased().split(separator: "+").map(String.init)
        let head = components.first ?? ""
        if head == "reverse" || head == "holo" || head.contains("holofoil") {
            return .holographic
        }
        if components.contains(where: { $0.hasPrefix("foil-") }) {
            return .holographic
        }
        if foil.isRainbow || foil.isEtched || foil.isAceFoil {
            return .holographic
        }
        return .subtle
    }

    /// Peak overlay opacity for this kind before tilt modulation.
    var peakOpacity: Double {
        switch self {
        case .none: 0
        case .subtle: 0.14
        case .holographic: 0.42
        }
    }
}

/// One sibling printing offered by the fullscreen viewer, with the
/// composed variant label already resolved by the detail ViewModel.
struct CardFullscreenVariantOption: Identifiable, Equatable {
    let card: PokemonCard
    let title: String

    var id: String { card.id }
    var shineKind: CardShineKind { CardShineKind.kind(for: card.foil) }
}

/// Pure zoom / pan / tilt state for the combined Pocket Tilt +
/// Immersive Zoom viewer. All geometry is value-typed and testable;
/// the View only renders it and forwards gestures.
struct CardFullscreenTransform: Equatable, Sendable {
    static let minScale: CGFloat = 1
    static let maxScale: CGFloat = 4
    static let doubleTapScale: CGFloat = 2.5
    static let maxTiltDegrees: Double = 14
    static let cardAspectRatio: CGFloat = 63.0 / 88.0

    private(set) var scale: CGFloat = 1
    private(set) var offset: CGSize = .zero
    private(set) var tiltXDegrees: Double = 0
    private(set) var tiltYDegrees: Double = 0

    var isZoomed: Bool { scale > 1.05 }
    var tiltMagnitude: Double {
        (tiltXDegrees * tiltXDegrees + tiltYDegrees * tiltYDegrees).squareRoot()
    }

    /// Card size fitted inside `container`, preserving card aspect.
    static func fittedCardSize(in container: CGSize) -> CGSize {
        guard container.width > 0, container.height > 0 else { return .zero }
        let width = min(container.width, container.height * cardAspectRatio)
        return CGSize(width: width, height: width / cardAspectRatio)
    }

    static func clampedScale(_ value: CGFloat) -> CGFloat {
        min(maxScale, max(minScale, value))
    }

    /// Pan clamp: the scaled card edge never leaves the fitted frame.
    static func clampedOffset(_ offset: CGSize, scale: CGFloat, cardSize: CGSize) -> CGSize {
        let maxX = max(0, cardSize.width * (scale - 1) / 2)
        let maxY = max(0, cardSize.height * (scale - 1) / 2)
        return CGSize(
            width: min(maxX, max(-maxX, offset.width)),
            height: min(maxY, max(-maxY, offset.height))
        )
    }

    static func clampedTilt(_ degrees: Double) -> Double {
        min(maxTiltDegrees, max(-maxTiltDegrees, degrees))
    }

    mutating func applyPinch(magnification: CGFloat, cardSize: CGSize) {
        scale = Self.clampedScale(scale * magnification)
        offset = Self.clampedOffset(offset, scale: scale, cardSize: cardSize)
        if scale <= Self.minScale {
            offset = .zero
        } else {
            tiltXDegrees = 0
            tiltYDegrees = 0
        }
    }

    mutating func applyPan(translation: CGSize, cardSize: CGSize) {
        guard isZoomed else { return }
        let moved = CGSize(width: offset.width + translation.width, height: offset.height + translation.height)
        offset = Self.clampedOffset(moved, scale: scale, cardSize: cardSize)
    }

    /// Double-tap toggle. Zooming in keeps the tapped point anchored;
    /// zooming out recentres.
    mutating func toggleZoom(tapLocation: CGPoint, cardSize: CGSize) {
        if isZoomed {
            scale = Self.minScale
            offset = .zero
            return
        }
        let target = Self.doubleTapScale
        let anchor = CGSize(
            width: tapLocation.x - cardSize.width / 2,
            height: tapLocation.y - cardSize.height / 2
        )
        let anchored = CGSize(
            width: -anchor.width * (target - 1),
            height: -anchor.height * (target - 1)
        )
        scale = target
        offset = Self.clampedOffset(anchored, scale: scale, cardSize: cardSize)
        tiltXDegrees = 0
        tiltYDegrees = 0
    }

    /// Drag tilt at rest scale: horizontal drag rotates around Y,
    /// vertical drag around X, both clamped.
    mutating func applyDragTilt(translation: CGSize) {
        guard !isZoomed else { return }
        tiltYDegrees = Self.clampedTilt(Double(translation.width) / 220 * Self.maxTiltDegrees)
        tiltXDegrees = Self.clampedTilt(-Double(translation.height) / 300 * Self.maxTiltDegrees)
    }

    /// Device-motion tilt relative to the gravity baseline captured
    /// when the viewer opened, so the resting pose reads as flat.
    mutating func applyGravityTilt(gravity: CardGravityVector, baseline: CardGravityVector) {
        guard !isZoomed else { return }
        tiltXDegrees = Self.clampedTilt((gravity.y - baseline.y) * 32)
        tiltYDegrees = Self.clampedTilt(-(gravity.x - baseline.x) * 32)
    }

    mutating func resetTilt() {
        tiltXDegrees = 0
        tiltYDegrees = 0
    }

    mutating func reset() {
        self = CardFullscreenTransform()
    }

    /// Live gesture preview: committed state plus in-flight pinch and
    /// drag, clamped exactly like the committed result will be.
    func applyingLive(pinch: CGFloat, drag: CGSize, cardSize: CGSize) -> CardFullscreenTransform {
        var live = self
        if pinch != 1 {
            live.applyPinch(magnification: pinch, cardSize: cardSize)
        }
        if drag != .zero {
            if live.isZoomed {
                live.applyPan(translation: drag, cardSize: cardSize)
            } else if pinch == 1 {
                live.applyDragTilt(translation: drag)
            }
        }
        return live
    }

    /// Normalized visible rect (0...1 card space) for the minimap.
    func visibleRect(cardSize: CGSize) -> CGRect {
        guard cardSize.width > 0, cardSize.height > 0, scale > 0 else {
            return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        let width = min(1, 1 / scale)
        let height = min(1, 1 / scale)
        let originX = 0.5 - width / 2 - offset.width / (cardSize.width * scale)
        let originY = 0.5 - height / 2 - offset.height / (cardSize.height * scale)
        return CGRect(
            x: min(1 - width, max(0, originX)),
            y: min(1 - height, max(0, originY)),
            width: width,
            height: height
        )
    }

    /// Shine opacity for a kind at the current tilt. Reduce Motion
    /// pins a low static value: present, never animated.
    func shineOpacity(kind: CardShineKind, reduceMotion: Bool) -> Double {
        guard kind != .none else { return 0 }
        if reduceMotion { return kind.peakOpacity * 0.45 }
        let tiltFactor = min(1, tiltMagnitude / Self.maxTiltDegrees)
        return kind.peakOpacity * (0.35 + 0.65 * tiltFactor)
    }
}

/// Typed gravity sample so motion math stays testable without
/// CoreMotion types leaking into the model.
struct CardGravityVector: Equatable, Sendable {
    let x: Double
    let y: Double
    let z: Double
}

/// Variant selection with wrap-around swipe / VoiceOver stepping.
struct CardFullscreenSelection: Equatable, Sendable {
    let count: Int
    private(set) var index: Int

    init(count: Int, initialIndex: Int) {
        self.count = max(1, count)
        index = min(max(0, initialIndex), self.count - 1)
    }

    var canStep: Bool { count > 1 }

    mutating func select(_ newIndex: Int) {
        guard newIndex >= 0, newIndex < count else { return }
        index = newIndex
    }

    /// Steps by `delta`, wrapping at both ends. Returns true when the
    /// visible variant actually changed.
    @discardableResult
    mutating func step(by delta: Int) -> Bool {
        guard canStep, delta != 0 else { return false }
        let wrapped = ((index + delta) % count + count) % count
        guard wrapped != index else { return false }
        index = wrapped
        return true
    }

    /// Horizontal swipe classification at rest scale: dominant,
    /// deliberate horizontal travel changes variant; anything else is
    /// tilt. Swipe left reveals the next printing.
    static func swipeDelta(translation: CGSize) -> Int {
        guard abs(translation.width) >= 72,
              abs(translation.width) > abs(translation.height) * 1.6 else {
            return 0
        }
        return translation.width < 0 ? 1 : -1
    }
}
