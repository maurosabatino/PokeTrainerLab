import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class CardFullscreenViewerTests {
    @Test
    func testCardTurnDoesNotMirrorTheBack() {
        let front = CardStockTurnProjection(angle: 0)
        let side = CardStockTurnProjection(angle: 90)
        let back = CardStockTurnProjection(angle: 180)
        #expect(!(front.isBack))
        #expect(isApproximatelyEqual(side.edgeOpacity, 1, accuracy: 0.001))
        #expect(back.isBack)
        #expect((back.faceAngle) == 0)
        #expect((back.edgeOpacity) == 0)
        #expect(CardStockTurnProjection(angle: 100).isBack)
        #expect(!(CardStockTurnProjection(angle: 80).isBack))
    }

    @Test
    func testInternationalBackOnlyForKnownMarketAndSets() {
        #expect(CardStockTurnProjection.hasKnownBack(setCode: "sv03", language: .appDefault))
        #expect(CardStockTurnProjection.hasKnownBack(setCode: "30th", language: .english))
        #expect(!(CardStockTurnProjection.hasKnownBack(setCode: "wc24", language: .english)))
        #expect(!(CardStockTurnProjection.hasKnownBack(setCode: "sv03", language: .japanese)))
    }

    @Test
    func testCardStockEdgeReversesAndStaysThinWhenTilting() {
        let neutral = CardStockProjection(tiltX: 0, tiltY: 0, cardWidth: 320)
        let right = CardStockProjection(tiltX: 7, tiltY: 14, cardWidth: 320)
        let left = CardStockProjection(tiltX: -7, tiltY: -14, cardWidth: 320)
        #expect((neutral.edge.width) == 0)
        #expect(isApproximatelyEqual(right.edge.width, -left.edge.width, accuracy: 0.001))
        #expect((right.edge.height) > (neutral.edge.height))
        #expect((left.edge.height) < (neutral.edge.height))
        #expect(abs(right.edge.width) < 3)
        #expect((right.shadow.width) == (-left.shadow.width))
        #expect((right.rimStrength) > (neutral.rimStrength))
    }

    private let cardSize = CGSize(width: 315, height: 440)

    // MARK: - Zoom / pan clamp

    @Test
    func test_pinchClampsScaleAndRecentresAtRest() {
        var transform = CardFullscreenTransform()
        transform.applyPinch(magnification: 10, cardSize: cardSize)
        #expect((transform.scale) == (CardFullscreenTransform.maxScale))
        transform.applyPan(translation: CGSize(width: 40, height: 40), cardSize: cardSize)
        #expect((transform.offset) != .zero)
        transform.applyPinch(magnification: 0.01, cardSize: cardSize)
        #expect((transform.scale) == (CardFullscreenTransform.minScale))
        #expect((transform.offset) == .zero)
    }

    @Test
    func test_panClampsToScaledCardEdges() {
        var transform = CardFullscreenTransform()
        transform.toggleZoom(
            tapLocation: CGPoint(x: cardSize.width / 2, y: cardSize.height / 2),
            cardSize: cardSize
        )
        transform.applyPan(translation: CGSize(width: 10_000, height: -10_000), cardSize: cardSize)
        let maxX = cardSize.width * (transform.scale - 1) / 2
        let maxY = cardSize.height * (transform.scale - 1) / 2
        #expect(isApproximatelyEqual(transform.offset.width, maxX, accuracy: 0.001))
        #expect(isApproximatelyEqual(transform.offset.height, -maxY, accuracy: 0.001))
    }

    @Test
    func test_panIgnoredAtRestScale() {
        var transform = CardFullscreenTransform()
        transform.applyPan(translation: CGSize(width: 80, height: 80), cardSize: cardSize)
        #expect((transform.offset) == .zero)
    }

    @Test
    func test_doubleTapAnchorsTappedPointAndTogglesBack() {
        var transform = CardFullscreenTransform()
        let tap = CGPoint(x: cardSize.width * 0.75, y: cardSize.height * 0.25)
        transform.toggleZoom(tapLocation: tap, cardSize: cardSize)
        #expect((transform.scale) == (CardFullscreenTransform.doubleTapScale))
        #expect((transform.offset.width) < 0)
        #expect((transform.offset.height) > 0)
        transform.toggleZoom(tapLocation: tap, cardSize: cardSize)
        #expect((transform.scale) == 1)
        #expect((transform.offset) == .zero)
    }

    @Test
    func test_visibleRectShrinksAndFollowsPan() {
        var transform = CardFullscreenTransform()
        #expect((transform.visibleRect(cardSize: cardSize)) == CGRect(x: 0, y: 0, width: 1, height: 1))
        transform.toggleZoom(
            tapLocation: CGPoint(x: cardSize.width / 2, y: cardSize.height / 2),
            cardSize: cardSize
        )
        let centred = transform.visibleRect(cardSize: cardSize)
        #expect(isApproximatelyEqual(centred.width, 1 / CardFullscreenTransform.doubleTapScale, accuracy: 0.001))
        #expect(isApproximatelyEqual(centred.minX, (1 - centred.width) / 2, accuracy: 0.001))
        transform.applyPan(translation: CGSize(width: -10_000, height: 0), cardSize: cardSize)
        let panned = transform.visibleRect(cardSize: cardSize)
        #expect(isApproximatelyEqual(panned.maxX, 1, accuracy: 0.001))
    }

    @Test
    func test_livePreviewClampsLikeCommit() {
        let transform = CardFullscreenTransform()
        let live = transform.applyingLive(pinch: 99, drag: .zero, cardSize: cardSize)
        #expect((live.scale) == (CardFullscreenTransform.maxScale))
        #expect((transform.scale) == 1)
    }

    // MARK: - Tilt clamp

    @Test
    func test_dragTiltClampsBothAxes() {
        var transform = CardFullscreenTransform()
        transform.applyDragTilt(translation: CGSize(width: 5_000, height: -5_000))
        #expect((transform.tiltYDegrees) == (CardFullscreenTransform.maxTiltDegrees))
        #expect((transform.tiltXDegrees) == (CardFullscreenTransform.maxTiltDegrees))
        transform.applyDragTilt(translation: CGSize(width: -5_000, height: 5_000))
        #expect((transform.tiltYDegrees) == (-CardFullscreenTransform.maxTiltDegrees))
        #expect((transform.tiltXDegrees) == (-CardFullscreenTransform.maxTiltDegrees))
    }

    @Test
    func test_gravityTiltIsRelativeToBaselineAndClamped() {
        var transform = CardFullscreenTransform()
        let baseline = CardGravityVector(x: 0, y: -1, z: 0)
        transform.applyGravityTilt(gravity: baseline, baseline: baseline)
        #expect(isApproximatelyEqual(transform.tiltXDegrees, 0, accuracy: 0.001))
        #expect(isApproximatelyEqual(transform.tiltYDegrees, 0, accuracy: 0.001))
        transform.applyGravityTilt(
            gravity: CardGravityVector(x: -2, y: 1, z: 0),
            baseline: baseline
        )
        #expect((transform.tiltXDegrees) == (CardFullscreenTransform.maxTiltDegrees))
        #expect((transform.tiltYDegrees) == (CardFullscreenTransform.maxTiltDegrees))
    }

    @Test
    func test_tiltDisabledWhileZoomed() {
        var transform = CardFullscreenTransform()
        transform.toggleZoom(
            tapLocation: CGPoint(x: cardSize.width / 2, y: cardSize.height / 2),
            cardSize: cardSize
        )
        transform.applyDragTilt(translation: CGSize(width: 200, height: 200))
        #expect(isApproximatelyEqual(transform.tiltMagnitude, 0, accuracy: 0.001))
    }

    // MARK: - Variant selection

    @Test
    func test_selectionWrapsAndRejectsOutOfRange() {
        var selection = CardFullscreenSelection(count: 3, initialIndex: 2)
        let steppedForward = selection.step(by: 1)
        #expect(steppedForward)
        #expect((selection.index) == 0)
        let steppedBackward = selection.step(by: -1)
        #expect(steppedBackward)
        #expect((selection.index) == 2)
        selection.select(9)
        #expect((selection.index) == 2)
        selection.select(1)
        #expect((selection.index) == 1)
    }

    @Test
    func test_singleVariantCannotStep() {
        var selection = CardFullscreenSelection(count: 1, initialIndex: 0)
        #expect(!(selection.canStep))
        let stepped = selection.step(by: 1)
        #expect(!stepped)
        #expect((selection.index) == 0)
    }

    @Test
    func test_swipeClassification() {
        #expect((CardFullscreenSelection.swipeDelta(translation: CGSize(width: -120, height: 10))) == 1)
        #expect((CardFullscreenSelection.swipeDelta(translation: CGSize(width: 120, height: -10))) == -1)
        #expect((CardFullscreenSelection.swipeDelta(translation: CGSize(width: -40, height: 0))) == 0)
        #expect((CardFullscreenSelection.swipeDelta(translation: CGSize(width: -100, height: 90))) == 0)
    }

    // MARK: - Shine eligibility

    @Test
    func test_shineEligibilityFromVariantSlugs() {
        #expect((CardShineKind.kind(for: nil)) == .none)
        #expect((CardShineKind.kind(for: CardFoil(type: "reverse", mask: "reverse"))) == .holographic)
        #expect((CardShineKind.kind(for: CardFoil(type: "reverse+stamp-30th-pokeday", mask: "reverse"))) == .holographic)
        #expect((CardShineKind.kind(for: CardFoil(type: "holo"))) == .holographic)
        #expect((CardShineKind.kind(for: CardFoil(type: "holo+foil-cosmos"))) == .holographic)
        #expect((CardShineKind.kind(for: CardFoil(type: "normal+stamp-1st-edition"))) == .subtle)
        #expect((CardShineKind.kind(for: CardFoil(type: "normal+size-jumbo"))) == .subtle)
    }

    @Test
    func test_shineOpacityFollowsTiltAndReduceMotionPinsIt() {
        var transform = CardFullscreenTransform()
        let flat = transform.shineOpacity(kind: .holographic, reduceMotion: false)
        transform.applyDragTilt(translation: CGSize(width: 220, height: 0))
        let tilted = transform.shineOpacity(kind: .holographic, reduceMotion: false)
        #expect(tilted > flat)
        #expect(tilted <= (CardShineKind.holographic.peakOpacity))
        let pinned = transform.shineOpacity(kind: .holographic, reduceMotion: true)
        #expect(isApproximatelyEqual(pinned, CardShineKind.holographic.peakOpacity * 0.45, accuracy: 0.001))
        #expect((transform.shineOpacity(kind: .none, reduceMotion: false)) == 0)
    }

    // MARK: - Shine pattern mapping

    private func pattern(
        _ foil: CardFoil?,
        rarity: String? = nil,
        setCode: String = "sv01"
    ) -> CardShinePattern {
        CardShinePatternMapper.pattern(for: CardShineInput(
            foil: foil,
            rarityDesignation: rarity,
            setCode: setCode
        ))
    }

    @Test
    func test_patternMappingFromVariantTokens() {
        #expect(pattern(nil) == .none)
        #expect(pattern(CardFoil(type: "reverse", mask: "reverse")) == .reverseFrame)
        #expect(pattern(CardFoil(type: "holo"), rarity: "Rare Holo") == .holoArtwork)
        #expect(pattern(CardFoil(type: "holo+foil-cosmos")) == .cosmos)
        #expect(pattern(CardFoil(type: "reverse+foil-galaxy", mask: "reverse")) == .cosmos)
        #expect(pattern(CardFoil(type: "holo+foil-cracked-ice")) == .crackedIce)
        #expect(pattern(CardFoil(type: "reverse+subtype-poke-ball", mask: "reverse")) == .pokeBall)
        #expect(pattern(CardFoil(type: "reverse+subtype-master-ball", mask: "reverse")) == .masterBall)
        #expect(pattern(CardFoil(type: "normal+stamp-30th-pokeday")) == .stampSeal)
        #expect(pattern(CardFoil(type: "normal+size-jumbo")) == .subtleSheen)
    }

    @Test
    func test_patternMappingEraAndRarityHeuristics() {
        // Neither set determines the foil pattern of a plain reverse.
        #expect(pattern(CardFoil(type: "reverse", mask: "reverse"), setCode: "sv03.5") == .reverseFrame)
        #expect(pattern(CardFoil(type: "reverse", mask: "reverse"), setCode: "sv08.5") == .reverseFrame)
        // Vintage holo = cosmos foil; modern full-art rarity = etched.
        #expect(pattern(CardFoil(type: "holo"), setCode: "base1") == .cosmos)
        #expect(pattern(CardFoil(type: "holo"), setCode: "neo1") == .cosmos)
        #expect(pattern(CardFoil(type: "holo"), rarity: "Special Illustration Rare") == .etchedFullArt)
        #expect(pattern(CardFoil(type: "holo"), rarity: "Ultra Rare") == .etchedFullArt)
        // Explicit token beats era heuristic.
        #expect(pattern(CardFoil(type: "reverse+subtype-master-ball", mask: "reverse"), setCode: "sv03.5") == .masterBall)
    }

    @Test
    func test_patternPointsDeterministicAndNormalized() {
        let first = CardShinePatternMapper.patternPoints(count: 40, seed: 151)
        let second = CardShinePatternMapper.patternPoints(count: 40, seed: 151)
        #expect(first == second)
        #expect(first.allSatisfy { (0 ... 1).contains($0.x) && (0 ... 1).contains($0.y) })
        #expect(CardShinePatternMapper.patternPoints(count: 0, seed: 1).isEmpty)
    }

    @Test
    func test_patternOpacityTiltAndReduceMotion() {
        var transform = CardFullscreenTransform()
        #expect((transform.shineOpacity(pattern: .none, reduceMotion: false)) == 0)
        let flat = transform.shineOpacity(pattern: .cosmos, reduceMotion: false)
        transform.applyDragTilt(translation: CGSize(width: 220, height: 0))
        #expect((transform.shineOpacity(pattern: .cosmos, reduceMotion: false)) > flat)
        #expect(isApproximatelyEqual(transform.shineOpacity(pattern: .cosmos, reduceMotion: true), CardShinePattern.cosmos.peakOpacity * 0.45, accuracy: 0.001))
    }

    @Test
    func test_shineSourcePrefersRealMalieLayers() {
        let foilURL = URL(string: "https://cdn.malie.io/foil.png")
        let etchURL = URL(string: "https://cdn.malie.io/etch.png")
        #expect((CardShineSource.resolve(
            images: CardImages(front: nil, foil: foilURL, etch: etchURL),
            pattern: .reverseFrame
        )) == .malieLayers(hasFoil: true, hasEtch: true))
        #expect((CardShineSource.resolve(
            images: CardImages(front: nil, etch: etchURL),
            pattern: .etchedFullArt
        )) == .malieLayers(hasFoil: false, hasEtch: true))
        #expect((CardShineSource.resolve(images: CardImages(front: nil), pattern: .cosmos)) == .procedural(.cosmos))
        #expect((CardShineSource.resolve(
            images: CardImages(front: nil, foil: foilURL),
            pattern: .none
        )) == .none)
    }

    // MARK: - Metal shine policy

    @Test
    func test_metalQualityFallbacksToLegacy() {
        // Reduce Motion and missing Metal keep the pre-Metal stack.
        #expect((CardMetalShinePolicy.quality(
            reduceMotion: true, metalAvailable: true, lowPowerMode: false, thermalPressure: false
        )) == .legacy)
        #expect((CardMetalShinePolicy.quality(
            reduceMotion: false, metalAvailable: false, lowPowerMode: false, thermalPressure: false
        )) == .legacy)
        // Low Power Mode and thermal pressure cap quality, not features.
        #expect((CardMetalShinePolicy.quality(
            reduceMotion: false, metalAvailable: true, lowPowerMode: true, thermalPressure: false
        )) == .reduced)
        #expect((CardMetalShinePolicy.quality(
            reduceMotion: false, metalAvailable: true, lowPowerMode: false, thermalPressure: true
        )) == .reduced)
        #expect((CardMetalShinePolicy.quality(
            reduceMotion: false, metalAvailable: true, lowPowerMode: false, thermalPressure: false
        )) == .full)
    }

    @Test
    func test_metalTimelineOnlyWhenMovingInForegroundAtFullQuality() {
        #expect(CardMetalShinePolicy.shouldAnimate(
            quality: .full, isSceneActive: true, isCardMoving: true
        ))
        #expect(!(CardMetalShinePolicy.shouldAnimate(
            quality: .full, isSceneActive: true, isCardMoving: false
        )))
        #expect(!(CardMetalShinePolicy.shouldAnimate(
            quality: .full, isSceneActive: false, isCardMoving: true
        )))
        #expect(!(CardMetalShinePolicy.shouldAnimate(
            quality: .reduced, isSceneActive: true, isCardMoving: true
        )))
        #expect(!(CardMetalShinePolicy.shouldAnimate(
            quality: .legacy, isSceneActive: true, isCardMoving: true
        )))
    }

    @Test
    func test_shaderPatternIndicesDistinctAndStable() {
        let patterns: [CardShinePattern] = [
            .none, .subtleSheen, .reverseFrame, .holoArtwork, .cosmos,
            .crackedIce, .pokeBall, .masterBall, .stampSeal, .etchedFullArt
        ]
        #expect((Set(patterns.map(\.shaderIndex)).count) == (patterns.count))
        #expect((CardShinePattern.none.shaderIndex) == 0)
        #expect((CardShinePattern.cosmos.shaderIndex) == 4)
        #expect((CardShinePattern.etchedFullArt.shaderIndex) == 9)
    }

    @Test
    func test_metalUniformsNormalizedAndClamped() {
        var transform = CardFullscreenTransform()
        let flat = CardMetalShineUniforms(transform: transform, pattern: .cosmos)
        #expect(isApproximatelyEqual(flat.tiltX, 0, accuracy: 0.001))
        #expect(isApproximatelyEqual(flat.tiltY, 0, accuracy: 0.001))
        #expect((flat.intensity) > 0)
        #expect((flat.intensity) <= 1)

        transform.applyDragTilt(translation: CGSize(width: 10_000, height: -10_000))
        let tilted = CardMetalShineUniforms(transform: transform, pattern: .cosmos)
        #expect(isApproximatelyEqual(tilted.tiltX, 1, accuracy: 0.001))
        #expect(isApproximatelyEqual(tilted.tiltY, 1, accuracy: 0.001))
        #expect((tilted.intensity) > (flat.intensity))

        let none = CardMetalShineUniforms(transform: transform, pattern: .none)
        #expect(isApproximatelyEqual(none.intensity, 0, accuracy: 0.001))
    }
}
/// Preserves the absolute tolerance of XCTest's former accuracy assertions.
func isApproximatelyEqual<T: FloatingPoint>(_ lhs: T, _ rhs: T, accuracy: T) -> Bool {
    lhs == rhs || abs(lhs - rhs) <= accuracy
}
