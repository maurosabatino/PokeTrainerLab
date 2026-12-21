import CoreMotion
import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

/// Combined fullscreen card viewer (mockups A + B, chosen by Mauro):
/// Pocket Tilt at rest — large centred card, CoreMotion/drag 3D tilt,
/// holographic shine on holo/reverse printings, variant chips — and
/// Immersive Zoom on pinch/double-tap — pan with clamp and a minimap
/// showing the visible area. Horizontal swipe steps sibling printings.
/// Geometry lives in `CardFullscreenTransform`; this view renders it.
struct CardDetailFullscreenSheet: View {
    @Environment(\.appTheme) private var appTheme
    private let options: [CardFullscreenVariantOption]
    private let onSelection: ((PokemonCard) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isShineAnimating = false
    @State private var selection: CardFullscreenSelection
    @State private var transform = CardFullscreenTransform()
    @State private var gravityBaseline: CardGravityVector?
    @State private var isDragging = false
    @GestureState private var pinchMagnification: CGFloat = 1
    @GestureState private var dragTranslation: CGSize = .zero
    @State private var motionManager: CMMotionManager = {
        let manager = CMMotionManager()
        manager.deviceMotionUpdateInterval = 1.0 / 30
        return manager
    }()

    init(
        card: PokemonCard,
        options: [CardFullscreenVariantOption],
        onSelection: ((PokemonCard) -> Void)? = nil
    ) {
        self.onSelection = onSelection
        self.options = options.isEmpty
            ? [CardFullscreenVariantOption(card: card, title: card.name)]
            : options
        let initial = self.options.firstIndex { $0.card.id == card.id } ?? 0
        _selection = State(
            initialValue: CardFullscreenSelection(count: self.options.count, initialIndex: initial)
        )
    }

    private var option: CardFullscreenVariantOption { options[selection.index] }

    /// Coarse tilt bucket so the shine activity window restarts on
    /// real movement, not on every CoreMotion sample.
    private var tiltActivityKey: Int {
        Int(transform.tiltXDegrees * 2) * 100 + Int(transform.tiltYDegrees * 2)
    }

    /// Reduce Motion and missing Metal both resolve to `.legacy`:
    /// the exact pre-Metal SwiftUI layer stack below.
    private var metalQuality: CardMetalShineQuality {
        if reduceMotion { return .legacy }
        return CardMetalShineAvailability.currentQuality
    }

    private func metalContext(live: CardFullscreenTransform) -> CardMetalShineContext {
        let quality = metalQuality
        return CardMetalShineContext(
            quality: quality,
            uniforms: CardMetalShineUniforms(transform: live, pattern: option.shinePattern),
            isAnimated: CardMetalShinePolicy.shouldAnimate(
                quality: quality,
                isSceneActive: scenePhase == .active,
                isCardMoving: isShineAnimating || isDragging
            )
        )
    }
    private var card: PokemonCard { option.card }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                viewer(containerSize: proxy.size)
            }
            .background { backdrop }
            .navigationTitle(card.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
        }
        .presentationBackground(PTLColors.fullscreenBackground)
        .preferredColorScheme(.dark)
        .task { startMotionTracking() }
        .onDisappear { stopMotionTracking() }
        .onChange(of: reduceMotion) { _, isReduced in
            if isReduced {
                stopMotionTracking()
                transform.resetTilt()
            } else {
                gravityBaseline = nil
                startMotionTracking()
            }
        }
        .sensoryFeedback(.selection, trigger: selection.index)
        // Metal timeline runs only while the tilt is actually moving:
        // each tilt bucket change restarts a short activity window,
        // then the shader freezes on a static frame (zero GPU cost).
        .task(id: tiltActivityKey) {
            isShineAnimating = true
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled {
                isShineAnimating = false
            }
        }
    }

    // MARK: - Toolbar (native Liquid Glass, separate items)

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
            }
            .accessibilityLabel(L10n.Common.close)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                toggleZoomFromToolbar()
            } label: {
                Image(systemName: transform.isZoomed ? "minus.magnifyingglass" : "plus.magnifyingglass")
            }
            .accessibilityLabel(transform.isZoomed ? L10n.CardDetail.fullscreenZoomOut : L10n.CardDetail.fullscreenZoomIn)
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, candidate in
                    Button {
                        selectVariant(at: index)
                    } label: {
                        if index == selection.index {
                            Label(candidate.title, systemImage: "checkmark")
                        } else {
                            Text(verbatim: candidate.title)
                        }
                    }
                }
            } label: {
                Image(systemName: "square.stack.3d.up")
            }
            .accessibilityLabel(L10n.CardDetail.fullscreenVariants)
            .disabled(!selection.canStep)
        }
    }

    // MARK: - Viewer

    private func viewer(containerSize: CGSize) -> some View {
        let chromeHeight: CGFloat = selection.canStep ? 132 : 84
        let stageSize = CGSize(
            width: max(0, containerSize.width - PTLSpacing.lg * 2),
            height: max(0, containerSize.height - chromeHeight)
        )
        let cardSize = CardFullscreenTransform.fittedCardSize(in: stageSize)
        let live = transform.applyingLive(pinch: pinchMagnification, drag: dragTranslation, cardSize: cardSize)
        return ZStack {
            cardStack(live: live, cardSize: cardSize)
                .frame(width: cardSize.width, height: cardSize.height)
                .rotation3DEffect(.degrees(live.tiltXDegrees), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
                .rotation3DEffect(.degrees(live.tiltYDegrees), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .scaleEffect(live.scale)
                .offset(live.offset)
                .gesture(dragGesture(cardSize: cardSize))
                .simultaneousGesture(pinchGesture(cardSize: cardSize))
                .onTapGesture(count: 2, coordinateSpace: .local) { location in
                    toggleZoom(tapLocation: location, cardSize: cardSize)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(card.name), \(option.title)"))
                .accessibilityValue(L10n.CardDetail.fullscreenZoomValue(Int((live.scale * 100).rounded())))
                .accessibilityHint(L10n.CardDetail.fullscreenHint)
                .accessibilityAction(named: Text(transform.isZoomed
                    ? L10n.CardDetail.fullscreenZoomOut
                    : L10n.CardDetail.fullscreenZoomIn)) {
                    toggleZoomFromToolbar(cardSize: cardSize)
                }
                .accessibilityAction(named: Text(L10n.CardDetail.fullscreenNextVariant)) {
                    stepVariant(by: 1)
                }
                .accessibilityAction(named: Text(L10n.CardDetail.fullscreenPreviousVariant)) {
                    stepVariant(by: -1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, PTLSpacing.md)

            if live.isZoomed {
                minimap(live: live, cardSize: cardSize)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(PTLSpacing.md)
                    .accessibilityHidden(true)
            }

            bottomChrome
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }

    private var backdrop: some View {
        ZStack {
            PTLColors.fullscreenBackground
            if let url = card.images.front {
                // Blurred backdrop: 256px is plenty under blur 48 (slice J).
                CachedAsyncImage(url: url, bucket: .rowThumbnail) { phase in
                    if case let .success(image) = phase {
                        image
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 48)
                            .saturation(1.4)
                            .opacity(0.45)
                    }
                }
                .clipped()
                .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea()
    }

    // MARK: - Card stack + shine

    private func cardStack(live: CardFullscreenTransform, cardSize: CGSize) -> some View {
        ZStack {
            CachedAsyncImage(url: card.images.front, bucket: .fullscreen) { phase in
                switch phase {
                case let .success(image):
                    image.resizable().scaledToFit()
                default:
                    appTheme.palette.surfaceMuted
                }
            }
            if metalQuality == .legacy {
                shineLayer(live: live, cardSize: cardSize)
                foilMaskLayer(live: live)
                etchLayer(live: live)
            } else {
                metalShineLayers(live: live)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.gridCard))
        .shadow(color: PTLColors.overlayShadow, radius: 24, y: 12)
        .id(option.id)
        .transition(.opacity)
    }

    /// Metal shine stack, fullscreen card only: real Malie foil
    /// mask and etch relief when present, differentiated procedural
    /// pattern shader otherwise (etch-only cards keep the pattern
    /// under the etching, exactly like the legacy stack).
    @ViewBuilder
    private func metalShineLayers(live: CardFullscreenTransform) -> some View {
        let context = metalContext(live: live)
        if context.uniforms.intensity > 0, card.images.foil == nil {
            CardMetalPatternShineView(pattern: option.shinePattern, context: context)
                .blendMode(.screen)
        }
        if let foilURL = card.images.foil, option.shinePattern != .none {
            CardMetalFoilShineView(url: foilURL, context: context)
        }
        if let etchURL = card.images.etch {
            CardMetalEtchShineView(
                url: etchURL,
                context: context,
                opacity: 0.18 + live.shineOpacity(pattern: .etchedFullArt, reduceMotion: false) * 0.6
            )
        }
    }

    /// Procedural pattern per printing type (legacy fallback). Masks are geometric
    /// approximations (TCGDex ships no artwork/foil mask): artwork
    /// window for holo/cosmos, frame band for reverse, seal corner
    /// for stamps, full-card texture for etched/ball/ice patterns.
    @ViewBuilder
    private func shineLayer(live: CardFullscreenTransform, cardSize: CGSize) -> some View {
        let pattern = option.shinePattern
        let opacity = live.shineOpacity(pattern: pattern, reduceMotion: reduceMotion)
        // Real Malie foil layer replaces the procedural pattern;
        // etch-only cards keep procedural shine under the etching.
        if opacity > 0, card.images.foil == nil {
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
        case .none:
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
        case .pokeBall:
            ballPattern(cardSize: cardSize, isMasterBall: false)
        case .masterBall:
            ballPattern(cardSize: cardSize, isMasterBall: true)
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

    private func ballPattern(cardSize: CGSize, isMasterBall: Bool) -> some View {
        Canvas { context, size in
            let diameter = size.width / 5
            let color = isMasterBall ? PTLColors.holoIridescence[2] : PTLColors.overlayText
            var row = 0
            var y = diameter / 2
            while y < size.height + diameter {
                let xOffset = row % 2 == 0 ? diameter / 2 : diameter
                var x = xOffset
                while x < size.width + diameter {
                    let rect = CGRect(x: x - diameter / 2, y: y - diameter / 2, width: diameter, height: diameter)
                    context.stroke(Path(ellipseIn: rect), with: .color(color.opacity(0.75)), lineWidth: 1.4)
                    var band = Path()
                    band.move(to: CGPoint(x: rect.minX, y: y))
                    band.addLine(to: CGPoint(x: rect.maxX, y: y))
                    context.stroke(band, with: .color(color.opacity(0.75)), lineWidth: 1.4)
                    let hub = CGRect(x: x - 3, y: y - 3, width: 6, height: 6)
                    context.fill(Path(ellipseIn: hub), with: .color(color.opacity(0.9)))
                    x += diameter
                }
                y += diameter * 0.92
                row += 1
            }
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
    private func foilMaskLayer(live: CardFullscreenTransform) -> some View {
        if let foilURL = card.images.foil, option.shinePattern != .none {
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
    private func etchLayer(live: CardFullscreenTransform) -> some View {
        if let etchURL = card.images.etch {
            CachedAsyncImage(url: etchURL, bucket: .fullscreen) { phase in
                if case let .success(image) = phase {
                    image.resizable().scaledToFit()
                }
            }
            .blendMode(.overlay)
            .opacity(0.18 + live.shineOpacity(pattern: .etchedFullArt, reduceMotion: reduceMotion) * 0.6)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Minimap + bottom chrome

    private func minimap(live: CardFullscreenTransform, cardSize: CGSize) -> some View {
        let mapSize = CGSize(width: 54, height: 54 / CardFullscreenTransform.cardAspectRatio)
        let visible = live.visibleRect(cardSize: cardSize)
        return ZStack(alignment: .topLeading) {
            CachedAsyncImage(url: card.images.front, bucket: .rowThumbnail) { phase in
                if case let .success(image) = phase {
                    image.resizable().scaledToFit()
                } else {
                    appTheme.palette.surfaceMuted
                }
            }
            .frame(width: mapSize.width, height: mapSize.height)
            .opacity(0.75)
            RoundedRectangle(cornerRadius: 3)
                .stroke(appTheme.palette.accent, lineWidth: 2)
                .frame(width: mapSize.width * visible.width, height: mapSize.height * visible.height)
                .offset(x: mapSize.width * visible.minX, y: mapSize.height * visible.minY)
        }
        .frame(width: mapSize.width, height: mapSize.height)
        .background(PTLColors.overlayScrim)
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
        .overlay {
            RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                .stroke(PTLColors.badgeStroke, lineWidth: 1)
        }
    }

    private var bottomChrome: some View {
        VStack(spacing: PTLSpacing.sm) {
            HStack(spacing: PTLSpacing.xs) {
                Text(verbatim: option.title)
                    .font(.headline)
                    .foregroundStyle(PTLColors.overlayText)
                if selection.canStep {
                    Text(verbatim: "\(selection.index + 1) / \(selection.count)")
                        .font(.subheadline)
                        .foregroundStyle(PTLColors.overlayText.opacity(0.75))
                }
            }
            .accessibilityElement(children: .combine)
            if selection.canStep {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: PTLSpacing.xs) {
                        ForEach(Array(options.enumerated()), id: \.element.id) { index, candidate in
                            variantChip(candidate, index: index)
                        }
                    }
                    .padding(.horizontal, PTLSpacing.md)
                }
            }
        }
        .padding(.vertical, PTLSpacing.sm)
    }

    private func variantChip(_ candidate: CardFullscreenVariantOption, index: Int) -> some View {
        let isSelected = index == selection.index
        return Button {
            selectVariant(at: index)
        } label: {
            Text(verbatim: candidate.title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? appTheme.palette.onAccent : PTLColors.overlayText)
                .padding(.horizontal, PTLSpacing.md)
                .frame(minHeight: 44)
                .background(isSelected ? appTheme.palette.accent : PTLColors.overlayScrim, in: Capsule())
                .overlay {
                    Capsule().stroke(PTLColors.badgeStroke, lineWidth: isSelected ? 0 : 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: candidate.title))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: - Gestures

    private func pinchGesture(cardSize: CGSize) -> some Gesture {
        MagnificationGesture()
            .updating($pinchMagnification) { value, state, _ in state = value }
            .onEnded { value in
                withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85)) {
                    transform.applyPinch(magnification: value, cardSize: cardSize)
                }
            }
    }

    private func dragGesture(cardSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($dragTranslation) { value, state, _ in state = value.translation }
            .onChanged { _ in isDragging = true }
            .onEnded { value in
                isDragging = false
                if transform.isZoomed {
                    transform.applyPan(translation: value.translation, cardSize: cardSize)
                    return
                }
                let delta = CardFullscreenSelection.swipeDelta(translation: value.translation)
                if delta != 0, stepVariant(by: delta) {
                    return
                }
                // Tilt springs back; motion recalibrates from here.
                gravityBaseline = nil
                withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.7)) {
                    transform.resetTilt()
                }
            }
    }

    private func toggleZoom(tapLocation: CGPoint, cardSize: CGSize) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.85)) {
            transform.toggleZoom(tapLocation: tapLocation, cardSize: cardSize)
        }
    }

    private func toggleZoomFromToolbar(cardSize: CGSize? = nil) {
        let size = cardSize ?? CGSize(width: 320, height: 320 / CardFullscreenTransform.cardAspectRatio)
        toggleZoom(tapLocation: CGPoint(x: size.width / 2, y: size.height / 2), cardSize: size)
    }

    // MARK: - Variant stepping

    @discardableResult
    private func stepVariant(by delta: Int) -> Bool {
        var next = selection
        guard next.step(by: delta) else { return false }
        applySelection(next)
        return true
    }

    private func selectVariant(at index: Int) {
        guard index != selection.index else { return }
        var next = selection
        next.select(index)
        applySelection(next)
    }

    private func applySelection(_ next: CardFullscreenSelection) {
        gravityBaseline = nil
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85)) {
            selection = next
            transform.reset()
        }
        onSelection?(options[next.index].card)
    }

    // MARK: - CoreMotion tilt

    private func startMotionTracking() {
        guard !reduceMotion else { return }
        #if !targetEnvironment(simulator)
        guard motionManager.isDeviceMotionAvailable, !motionManager.isDeviceMotionActive else { return }
        // Callback runs on .main OperationQueue; MainActor.assumeIsolated
        // makes the @State mutations explicit under strict isolation.
        motionManager.startDeviceMotionUpdates(to: .main) { motion, _ in
            guard let motion else { return }
            MainActor.assumeIsolated {
                guard !isDragging, !transform.isZoomed else { return }
                let gravity = CardGravityVector(
                    x: motion.gravity.x,
                    y: motion.gravity.y,
                    z: motion.gravity.z
                )
                guard let baseline = gravityBaseline else {
                    gravityBaseline = gravity
                    return
                }
                var next = transform
                next.applyGravityTilt(gravity: gravity, baseline: baseline)
                let moved = abs(next.tiltXDegrees - transform.tiltXDegrees)
                    + abs(next.tiltYDegrees - transform.tiltYDegrees)
                if moved > 0.25 {
                    transform = next
                }
            }
        }
        #endif
    }

    private func stopMotionTracking() {
        #if !targetEnvironment(simulator)
        motionManager.stopDeviceMotionUpdates()
        #endif
    }
}

#Preview {
    CardDetailFullscreenSheet(
        card: TestPreviewFactory.card(),
        options: [CardFullscreenVariantOption(card: TestPreviewFactory.card(), title: "Regular")]
    )
}
