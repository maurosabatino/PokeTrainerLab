import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class CardFullscreenViewerTests: XCTestCase {
    func testCardTurnDoesNotMirrorTheBack() {
        let front = CardStockTurnProjection(angle: 0)
        let side = CardStockTurnProjection(angle: 90)
        let back = CardStockTurnProjection(angle: 180)
        XCTAssertFalse(front.isBack)
        XCTAssertEqual(side.edgeOpacity, 1, accuracy: 0.001)
        XCTAssertTrue(back.isBack)
        XCTAssertEqual(back.faceAngle, 0)
        XCTAssertEqual(back.edgeOpacity, 0)
        XCTAssertTrue(CardStockTurnProjection(angle: 100).isBack)
        XCTAssertFalse(CardStockTurnProjection(angle: 80).isBack)
    }

    func testInternationalBackOnlyForKnownMarketAndSets() {
        XCTAssertTrue(CardStockTurnProjection.hasKnownBack(setCode: "sv03", language: .appDefault))
        XCTAssertTrue(CardStockTurnProjection.hasKnownBack(setCode: "30th", language: .english))
        XCTAssertFalse(CardStockTurnProjection.hasKnownBack(setCode: "wc24", language: .english))
        XCTAssertFalse(CardStockTurnProjection.hasKnownBack(setCode: "sv03", language: .japanese))
    }

    func testCardStockEdgeReversesAndStaysThinWhenTilting() {
        let neutral = CardStockProjection(tiltX: 0, tiltY: 0, cardWidth: 320)
        let right = CardStockProjection(tiltX: 7, tiltY: 14, cardWidth: 320)
        let left = CardStockProjection(tiltX: -7, tiltY: -14, cardWidth: 320)
        XCTAssertEqual(neutral.edge.width, 0)
        XCTAssertEqual(right.edge.width, -left.edge.width, accuracy: 0.001)
        XCTAssertGreaterThan(right.edge.height, neutral.edge.height)
        XCTAssertLessThan(left.edge.height, neutral.edge.height)
        XCTAssertLessThan(abs(right.edge.width), 3)
        XCTAssertEqual(right.shadow.width, -left.shadow.width)
        XCTAssertGreaterThan(right.rimStrength, neutral.rimStrength)
    }

    private let cardSize = CGSize(width: 315, height: 440)

    // MARK: - Zoom / pan clamp

    func test_pinchClampsScaleAndRecentresAtRest() {
        var transform = CardFullscreenTransform()
        transform.applyPinch(magnification: 10, cardSize: cardSize)
        XCTAssertEqual(transform.scale, CardFullscreenTransform.maxScale)
        transform.applyPan(translation: CGSize(width: 40, height: 40), cardSize: cardSize)
        XCTAssertNotEqual(transform.offset, .zero)
        transform.applyPinch(magnification: 0.01, cardSize: cardSize)
        XCTAssertEqual(transform.scale, CardFullscreenTransform.minScale)
        XCTAssertEqual(transform.offset, .zero)
    }

    func test_panClampsToScaledCardEdges() {
        var transform = CardFullscreenTransform()
        transform.toggleZoom(
            tapLocation: CGPoint(x: cardSize.width / 2, y: cardSize.height / 2),
            cardSize: cardSize
        )
        transform.applyPan(translation: CGSize(width: 10_000, height: -10_000), cardSize: cardSize)
        let maxX = cardSize.width * (transform.scale - 1) / 2
        let maxY = cardSize.height * (transform.scale - 1) / 2
        XCTAssertEqual(transform.offset.width, maxX, accuracy: 0.001)
        XCTAssertEqual(transform.offset.height, -maxY, accuracy: 0.001)
    }

    func test_panIgnoredAtRestScale() {
        var transform = CardFullscreenTransform()
        transform.applyPan(translation: CGSize(width: 80, height: 80), cardSize: cardSize)
        XCTAssertEqual(transform.offset, .zero)
    }

    func test_doubleTapAnchorsTappedPointAndTogglesBack() {
        var transform = CardFullscreenTransform()
        let tap = CGPoint(x: cardSize.width * 0.75, y: cardSize.height * 0.25)
        transform.toggleZoom(tapLocation: tap, cardSize: cardSize)
        XCTAssertEqual(transform.scale, CardFullscreenTransform.doubleTapScale)
        XCTAssertLessThan(transform.offset.width, 0)
        XCTAssertGreaterThan(transform.offset.height, 0)
        transform.toggleZoom(tapLocation: tap, cardSize: cardSize)
        XCTAssertEqual(transform.scale, 1)
        XCTAssertEqual(transform.offset, .zero)
    }

    func test_visibleRectShrinksAndFollowsPan() {
        var transform = CardFullscreenTransform()
        XCTAssertEqual(transform.visibleRect(cardSize: cardSize), CGRect(x: 0, y: 0, width: 1, height: 1))
        transform.toggleZoom(
            tapLocation: CGPoint(x: cardSize.width / 2, y: cardSize.height / 2),
            cardSize: cardSize
        )
        let centred = transform.visibleRect(cardSize: cardSize)
        XCTAssertEqual(centred.width, 1 / CardFullscreenTransform.doubleTapScale, accuracy: 0.001)
        XCTAssertEqual(centred.minX, (1 - centred.width) / 2, accuracy: 0.001)
        transform.applyPan(translation: CGSize(width: -10_000, height: 0), cardSize: cardSize)
        let panned = transform.visibleRect(cardSize: cardSize)
        XCTAssertEqual(panned.maxX, 1, accuracy: 0.001)
    }

    func test_livePreviewClampsLikeCommit() {
        let transform = CardFullscreenTransform()
        let live = transform.applyingLive(pinch: 99, drag: .zero, cardSize: cardSize)
        XCTAssertEqual(live.scale, CardFullscreenTransform.maxScale)
        XCTAssertEqual(transform.scale, 1)
    }

    // MARK: - Tilt clamp

    func test_dragTiltClampsBothAxes() {
        var transform = CardFullscreenTransform()
        transform.applyDragTilt(translation: CGSize(width: 5_000, height: -5_000))
        XCTAssertEqual(transform.tiltYDegrees, CardFullscreenTransform.maxTiltDegrees)
        XCTAssertEqual(transform.tiltXDegrees, CardFullscreenTransform.maxTiltDegrees)
        transform.applyDragTilt(translation: CGSize(width: -5_000, height: 5_000))
        XCTAssertEqual(transform.tiltYDegrees, -CardFullscreenTransform.maxTiltDegrees)
        XCTAssertEqual(transform.tiltXDegrees, -CardFullscreenTransform.maxTiltDegrees)
    }

    func test_gravityTiltIsRelativeToBaselineAndClamped() {
        var transform = CardFullscreenTransform()
        let baseline = CardGravityVector(x: 0, y: -1, z: 0)
        transform.applyGravityTilt(gravity: baseline, baseline: baseline)
        XCTAssertEqual(transform.tiltXDegrees, 0, accuracy: 0.001)
        XCTAssertEqual(transform.tiltYDegrees, 0, accuracy: 0.001)
        transform.applyGravityTilt(
            gravity: CardGravityVector(x: -2, y: 1, z: 0),
            baseline: baseline
        )
        XCTAssertEqual(transform.tiltXDegrees, CardFullscreenTransform.maxTiltDegrees)
        XCTAssertEqual(transform.tiltYDegrees, CardFullscreenTransform.maxTiltDegrees)
    }

    func test_tiltDisabledWhileZoomed() {
        var transform = CardFullscreenTransform()
        transform.toggleZoom(
            tapLocation: CGPoint(x: cardSize.width / 2, y: cardSize.height / 2),
            cardSize: cardSize
        )
        transform.applyDragTilt(translation: CGSize(width: 200, height: 200))
        XCTAssertEqual(transform.tiltMagnitude, 0, accuracy: 0.001)
    }

    // MARK: - Variant selection

    func test_selectionWrapsAndRejectsOutOfRange() {
        var selection = CardFullscreenSelection(count: 3, initialIndex: 2)
        XCTAssertTrue(selection.step(by: 1))
        XCTAssertEqual(selection.index, 0)
        XCTAssertTrue(selection.step(by: -1))
        XCTAssertEqual(selection.index, 2)
        selection.select(9)
        XCTAssertEqual(selection.index, 2)
        selection.select(1)
        XCTAssertEqual(selection.index, 1)
    }

    func test_singleVariantCannotStep() {
        var selection = CardFullscreenSelection(count: 1, initialIndex: 0)
        XCTAssertFalse(selection.canStep)
        XCTAssertFalse(selection.step(by: 1))
        XCTAssertEqual(selection.index, 0)
    }

    func test_swipeClassification() {
        XCTAssertEqual(CardFullscreenSelection.swipeDelta(translation: CGSize(width: -120, height: 10)), 1)
        XCTAssertEqual(CardFullscreenSelection.swipeDelta(translation: CGSize(width: 120, height: -10)), -1)
        XCTAssertEqual(CardFullscreenSelection.swipeDelta(translation: CGSize(width: -40, height: 0)), 0)
        XCTAssertEqual(CardFullscreenSelection.swipeDelta(translation: CGSize(width: -100, height: 90)), 0)
    }

    // MARK: - Shine eligibility

    func test_shineEligibilityFromVariantSlugs() {
        XCTAssertEqual(CardShineKind.kind(for: nil), .none)
        XCTAssertEqual(CardShineKind.kind(for: CardFoil(type: "reverse", mask: "reverse")), .holographic)
        XCTAssertEqual(
            CardShineKind.kind(for: CardFoil(type: "reverse+stamp-30th-pokeday", mask: "reverse")),
            .holographic
        )
        XCTAssertEqual(CardShineKind.kind(for: CardFoil(type: "holo")), .holographic)
        XCTAssertEqual(CardShineKind.kind(for: CardFoil(type: "holo+foil-cosmos")), .holographic)
        XCTAssertEqual(CardShineKind.kind(for: CardFoil(type: "normal+stamp-1st-edition")), .subtle)
        XCTAssertEqual(CardShineKind.kind(for: CardFoil(type: "normal+size-jumbo")), .subtle)
    }

    func test_shineOpacityFollowsTiltAndReduceMotionPinsIt() {
        var transform = CardFullscreenTransform()
        let flat = transform.shineOpacity(kind: .holographic, reduceMotion: false)
        transform.applyDragTilt(translation: CGSize(width: 220, height: 0))
        let tilted = transform.shineOpacity(kind: .holographic, reduceMotion: false)
        XCTAssertGreaterThan(tilted, flat)
        XCTAssertLessThanOrEqual(tilted, CardShineKind.holographic.peakOpacity)
        let pinned = transform.shineOpacity(kind: .holographic, reduceMotion: true)
        XCTAssertEqual(pinned, CardShineKind.holographic.peakOpacity * 0.45, accuracy: 0.001)
        XCTAssertEqual(transform.shineOpacity(kind: .none, reduceMotion: false), 0)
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

    func test_patternMappingFromVariantTokens() {
        XCTAssertEqual(pattern(nil), .none)
        XCTAssertEqual(pattern(CardFoil(type: "reverse", mask: "reverse")), .reverseFrame)
        XCTAssertEqual(pattern(CardFoil(type: "holo"), rarity: "Rare Holo"), .holoArtwork)
        XCTAssertEqual(pattern(CardFoil(type: "holo+foil-cosmos")), .cosmos)
        XCTAssertEqual(pattern(CardFoil(type: "reverse+foil-galaxy", mask: "reverse")), .cosmos)
        XCTAssertEqual(pattern(CardFoil(type: "holo+foil-cracked-ice")), .crackedIce)
        XCTAssertEqual(pattern(CardFoil(type: "reverse+subtype-poke-ball", mask: "reverse")), .pokeBall)
        XCTAssertEqual(pattern(CardFoil(type: "reverse+subtype-master-ball", mask: "reverse")), .masterBall)
        XCTAssertEqual(pattern(CardFoil(type: "normal+stamp-30th-pokeday")), .stampSeal)
        XCTAssertEqual(pattern(CardFoil(type: "normal+size-jumbo")), .subtleSheen)
    }

    func test_patternMappingEraAndRarityHeuristics() {
        // Neither set determines the foil pattern of a plain reverse.
        XCTAssertEqual(
            pattern(CardFoil(type: "reverse", mask: "reverse"), setCode: "sv03.5"),
            .reverseFrame
        )
        XCTAssertEqual(
            pattern(CardFoil(type: "reverse", mask: "reverse"), setCode: "sv08.5"),
            .reverseFrame
        )
        // Vintage holo = cosmos foil; modern full-art rarity = etched.
        XCTAssertEqual(pattern(CardFoil(type: "holo"), setCode: "base1"), .cosmos)
        XCTAssertEqual(pattern(CardFoil(type: "holo"), setCode: "neo1"), .cosmos)
        XCTAssertEqual(
            pattern(CardFoil(type: "holo"), rarity: "Special Illustration Rare"),
            .etchedFullArt
        )
        XCTAssertEqual(pattern(CardFoil(type: "holo"), rarity: "Ultra Rare"), .etchedFullArt)
        // Explicit token beats era heuristic.
        XCTAssertEqual(
            pattern(CardFoil(type: "reverse+subtype-master-ball", mask: "reverse"), setCode: "sv03.5"),
            .masterBall
        )
    }

    func test_patternPointsDeterministicAndNormalized() {
        let first = CardShinePatternMapper.patternPoints(count: 40, seed: 151)
        let second = CardShinePatternMapper.patternPoints(count: 40, seed: 151)
        XCTAssertEqual(first, second)
        XCTAssertTrue(first.allSatisfy { (0 ... 1).contains($0.x) && (0 ... 1).contains($0.y) })
        XCTAssertTrue(CardShinePatternMapper.patternPoints(count: 0, seed: 1).isEmpty)
    }

    func test_patternOpacityTiltAndReduceMotion() {
        var transform = CardFullscreenTransform()
        XCTAssertEqual(transform.shineOpacity(pattern: .none, reduceMotion: false), 0)
        let flat = transform.shineOpacity(pattern: .cosmos, reduceMotion: false)
        transform.applyDragTilt(translation: CGSize(width: 220, height: 0))
        XCTAssertGreaterThan(transform.shineOpacity(pattern: .cosmos, reduceMotion: false), flat)
        XCTAssertEqual(
            transform.shineOpacity(pattern: .cosmos, reduceMotion: true),
            CardShinePattern.cosmos.peakOpacity * 0.45,
            accuracy: 0.001
        )
    }

    func test_shineSourcePrefersRealMalieLayers() {
        let foilURL = URL(string: "https://cdn.malie.io/foil.png")
        let etchURL = URL(string: "https://cdn.malie.io/etch.png")
        XCTAssertEqual(
            CardShineSource.resolve(
                images: CardImages(front: nil, foil: foilURL, etch: etchURL),
                pattern: .reverseFrame
            ),
            .malieLayers(hasFoil: true, hasEtch: true)
        )
        XCTAssertEqual(
            CardShineSource.resolve(
                images: CardImages(front: nil, etch: etchURL),
                pattern: .etchedFullArt
            ),
            .malieLayers(hasFoil: false, hasEtch: true)
        )
        XCTAssertEqual(
            CardShineSource.resolve(images: CardImages(front: nil), pattern: .cosmos),
            .procedural(.cosmos)
        )
        XCTAssertEqual(
            CardShineSource.resolve(
                images: CardImages(front: nil, foil: foilURL),
                pattern: .none
            ),
            .none
        )
    }

    // MARK: - Metal shine policy

    func test_metalQualityFallbacksToLegacy() {
        // Reduce Motion and missing Metal keep the pre-Metal stack.
        XCTAssertEqual(
            CardMetalShinePolicy.quality(
                reduceMotion: true, metalAvailable: true, lowPowerMode: false, thermalPressure: false
            ),
            .legacy
        )
        XCTAssertEqual(
            CardMetalShinePolicy.quality(
                reduceMotion: false, metalAvailable: false, lowPowerMode: false, thermalPressure: false
            ),
            .legacy
        )
        // Low Power Mode and thermal pressure cap quality, not features.
        XCTAssertEqual(
            CardMetalShinePolicy.quality(
                reduceMotion: false, metalAvailable: true, lowPowerMode: true, thermalPressure: false
            ),
            .reduced
        )
        XCTAssertEqual(
            CardMetalShinePolicy.quality(
                reduceMotion: false, metalAvailable: true, lowPowerMode: false, thermalPressure: true
            ),
            .reduced
        )
        XCTAssertEqual(
            CardMetalShinePolicy.quality(
                reduceMotion: false, metalAvailable: true, lowPowerMode: false, thermalPressure: false
            ),
            .full
        )
    }

    func test_metalTimelineOnlyWhenMovingInForegroundAtFullQuality() {
        XCTAssertTrue(CardMetalShinePolicy.shouldAnimate(
            quality: .full, isSceneActive: true, isCardMoving: true
        ))
        XCTAssertFalse(CardMetalShinePolicy.shouldAnimate(
            quality: .full, isSceneActive: true, isCardMoving: false
        ))
        XCTAssertFalse(CardMetalShinePolicy.shouldAnimate(
            quality: .full, isSceneActive: false, isCardMoving: true
        ))
        XCTAssertFalse(CardMetalShinePolicy.shouldAnimate(
            quality: .reduced, isSceneActive: true, isCardMoving: true
        ))
        XCTAssertFalse(CardMetalShinePolicy.shouldAnimate(
            quality: .legacy, isSceneActive: true, isCardMoving: true
        ))
    }

    func test_shaderPatternIndicesDistinctAndStable() {
        let patterns: [CardShinePattern] = [
            .none, .subtleSheen, .reverseFrame, .holoArtwork, .cosmos,
            .crackedIce, .pokeBall, .masterBall, .stampSeal, .etchedFullArt
        ]
        XCTAssertEqual(Set(patterns.map(\.shaderIndex)).count, patterns.count)
        XCTAssertEqual(CardShinePattern.none.shaderIndex, 0)
        XCTAssertEqual(CardShinePattern.cosmos.shaderIndex, 4)
        XCTAssertEqual(CardShinePattern.etchedFullArt.shaderIndex, 9)
    }

    func test_metalUniformsNormalizedAndClamped() {
        var transform = CardFullscreenTransform()
        let flat = CardMetalShineUniforms(transform: transform, pattern: .cosmos)
        XCTAssertEqual(flat.tiltX, 0, accuracy: 0.001)
        XCTAssertEqual(flat.tiltY, 0, accuracy: 0.001)
        XCTAssertGreaterThan(flat.intensity, 0)
        XCTAssertLessThanOrEqual(flat.intensity, 1)

        transform.applyDragTilt(translation: CGSize(width: 10_000, height: -10_000))
        let tilted = CardMetalShineUniforms(transform: transform, pattern: .cosmos)
        XCTAssertEqual(tilted.tiltX, 1, accuracy: 0.001)
        XCTAssertEqual(tilted.tiltY, 1, accuracy: 0.001)
        XCTAssertGreaterThan(tilted.intensity, flat.intensity)

        let none = CardMetalShineUniforms(transform: transform, pattern: .none)
        XCTAssertEqual(none.intensity, 0, accuracy: 0.001)
    }
}
