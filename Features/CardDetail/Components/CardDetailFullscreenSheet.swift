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
    @State private var turn: Double = 0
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

    private var metalQuality: CardMetalShineQuality {
        if reduceMotion { return .legacy }
        return CardMetalShineAvailability.currentQuality
    }

    private func metalContext(live: CardFullscreenTransform) -> CardMetalShineContext {
        CardMetalShineContext(quality: metalQuality, uniforms: CardMetalShineUniforms(transform: live, pattern: option.shinePattern))
    }

    private var canShowBack: Bool { option.hasKnownBack }

    private var isShowingBack: Bool { turn == 180 }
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { startMotionTracking() } else { stopMotionTracking() }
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
        let drag = reduceMotion && !transform.isZoomed ? .zero : dragTranslation
        let live = transform.applyingLive(pinch: pinchMagnification, drag: drag, cardSize: cardSize)
        let stock = CardStockProjection(tiltX: live.tiltXDegrees, tiltY: live.tiltYDegrees, cardWidth: cardSize.width)
        return ZStack {
            SatinCardTurn(angle: turn + live.tiltYDegrees, pitch: live.tiltXDegrees, stock: stock, canShowBack: canShowBack) { yaw in
                let optical = live.illuminated(atYaw: yaw)
                CardFullscreenArtwork(option: option, live: optical, context: metalContext(live: optical))
            }
                .frame(width: cardSize.width, height: cardSize.height)
                .background { cardContactShadow(stock).opacity(live.isZoomed ? 0 : 1) }
                .scaleEffect(live.scale)
                .offset(live.offset)
                .gesture(dragGesture(cardSize: cardSize))
                .simultaneousGesture(pinchGesture(cardSize: cardSize))
                .onTapGesture(count: 2, coordinateSpace: .local) { location in
                    toggleZoom(tapLocation: location, cardSize: cardSize)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: isShowingBack ? L10n.CardDetail.fullscreenBack : "\(card.name), \(option.title)"))
                .accessibilityIdentifier("cardFullscreen.stock")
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

    private func cardContactShadow(_ stock: CardStockProjection) -> some View {
        RoundedRectangle(cornerRadius: PTLCornerRadius.gridCard)
            .fill(PTLColors.overlayShadow)
            .scaleEffect(0.98)
            .blur(radius: 16)
            .offset(stock.shadow)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    private var backdrop: some View {
        ZStack {
            PTLColors.fullscreenBackground
            RadialGradient(
                colors: [PTLColors.overlayText.opacity(0.15), .clear],
                center: UnitPoint(x: 0.5, y: 0.42), startRadius: 8, endRadius: 410
            )
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    // MARK: - Minimap + bottom chrome

    private func minimap(live: CardFullscreenTransform, cardSize: CGSize) -> some View {
        let mapSize = CGSize(width: 54, height: 54 / CardFullscreenTransform.cardAspectRatio)
        let visible = live.visibleRect(cardSize: cardSize)
        return ZStack(alignment: .topLeading) {
            Group {
                if isShowingBack {
                    Image(.cardBackInternational).resizable().scaledToFit()
                } else {
                    CachedAsyncImage(urls: card.images.frontCandidates, bucket: .rowThumbnail) { phase in
                        if case let .success(image) = phase {
                            image.resizable().scaledToFit()
                        } else {
                            appTheme.palette.surfaceMuted
                        }
                    }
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
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 60)
            .overlay(alignment: .trailing) {
                if canShowBack {
                    Button(action: flipCard) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PTLColors.overlayText)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.CardDetail.fullscreenFlip)
                    .accessibilityIdentifier("cardFullscreen.flip")
                    .padding(.trailing, PTLSpacing.md)
                }
            }
            .frame(maxWidth: .infinity)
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

    private func flipCard() {
        guard canShowBack else { return }
        gravityBaseline = nil
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.48)) {
            transform.reset()
            turn = isShowingBack ? 0 : 180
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
        withAnimation(nil) { turn = 0 }
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85)) {
            selection = next
            transform.reset()
        }
        onSelection?(options[next.index].card)
    }

    // MARK: - CoreMotion tilt

    private func startMotionTracking() {
        guard !reduceMotion, scenePhase == .active else { return }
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
