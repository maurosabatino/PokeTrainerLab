import CoreMotion
import SwiftUI
import PokeTrainerLabDomain

enum CardTiltConfiguration {
    static let maxDegrees: Double = 15.0
    static let motionUpdateInterval: Double = 1.0 / 30
    static let motionDeadzone: Double = 0.3
    static let dragMaxWidth: Double = 300
    static let dragMaxHeight: Double = 420
}

struct CardDetailFullscreenSheet: View {
    let card: PokemonCard

    @State private var tiltX: Double = 0
    @State private var tiltY: Double = 0
    @State private var isEffectActive = false
    @State private var motionManager: CMMotionManager = {
        let manager = CMMotionManager()
        manager.deviceMotionUpdateInterval = CardTiltConfiguration.motionUpdateInterval
        return manager
    }()
    @State private var scale: CGFloat = 1.0
    @GestureState private var pinchScale: CGFloat = 1.0

    private var hasFoilEffect: Bool {
        card.foil != nil && card.images.foil != nil
    }

    var body: some View {
        ZStack {
            PTLColors.fullscreenBackground

            if let url = card.images.front {
                CachedAsyncImage(url: url) { phase in
                    if case let .success(img) = phase {
                        img
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 40)
                            .saturation(1.5)
                            .opacity(0.5)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }

            foilCardStack
                .aspectRatio(63.0 / 88.0, contentMode: .fit)
                .padding(.horizontal, PTLSpacing.lg)
                .rotation3DEffect(.degrees(tiltX), axis: (x: 1, y: 0, z: 0))
                .rotation3DEffect(.degrees(tiltY), axis: (x: 0, y: 1, z: 0))
                .scaleEffect(scale * pinchScale)
                .gesture(magnificationGesture)
                .simultaneousGesture(tiltDragGesture)
        }
        .ignoresSafeArea()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(PTLColors.fullscreenBackground)
        .onAppear {
            isEffectActive = true
            startMotionTracking()
        }
        .onDisappear { stopMotionTracking() }
    }

    // MARK: - Card stack

    private var foilCardStack: some View {
        ZStack {
            CachedAsyncImage(url: card.images.front) { phase in
                switch phase {
                case let .success(img):
                    img.resizable().scaledToFit()
                default:
                    Color(.secondarySystemFill)
                }
            }

            if hasFoilEffect, isEffectActive {
                foilGradientLayer
                etchLayer
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: PTLColors.overlayShadow, radius: 24, y: 12)
    }

    // MARK: - Foil layers

    @ViewBuilder
    private var foilGradientLayer: some View {
        if let foilURL = card.images.foil {
            TimelineView(.periodic(from: .now, by: 1.0 / 30)) { context in
                let elapsed = context.date.timeIntervalSinceReferenceDate
                let autoAngle = elapsed.truncatingRemainder(dividingBy: 12) / 12 * 360
                iridescenceGradient(phase: autoAngle + tiltY * 4)
            }
            .mask {
                CachedAsyncImage(url: foilURL) { phase in
                    if case let .success(img) = phase {
                        img.resizable().scaledToFit().luminanceToAlpha()
                    } else {
                        Color.clear
                    }
                }
            }
            .blendMode(.screen)
            .opacity(0.38)
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var etchLayer: some View {
        if let etchURL = card.images.etch {
            CachedAsyncImage(url: etchURL) { phase in
                if case let .success(img) = phase {
                    img.resizable().scaledToFit()
                }
            }
            .blendMode(.overlay)
            .opacity(0.4)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Gradient

    @ViewBuilder
    private func iridescenceGradient(phase: Double) -> some View {
        if #available(iOS 18.0, *) {
            meshGradient(phase: phase)
        } else {
            AngularGradient(
                colors: [
                    Color(hue: 0.58, saturation: 0.50, brightness: 0.95),
                    Color(hue: 0.72, saturation: 0.45, brightness: 0.90),
                    Color(hue: 0.88, saturation: 0.40, brightness: 0.95),
                    Color(hue: 0.08, saturation: 0.50, brightness: 0.90),
                    Color(hue: 0.42, saturation: 0.45, brightness: 0.92),
                    Color(hue: 0.58, saturation: 0.50, brightness: 0.95)
                ],
                center: .center
            )
            .hueRotation(.degrees(phase))
        }
    }

    @available(iOS 18.0, *)
    private func meshGradient(phase: Double) -> some View {
        let hue = phase.truncatingRemainder(dividingBy: 360) / 360
        let normalized = hue < 0 ? hue + 1 : hue
        // 2/3 of the spectrum: skips the yellow-green band for a more pearl/prismatic look
        let hueSpread = 0.65
        return MeshGradient(
            width: 3,
            height: 3,
            points: [
                .init(0, 0), .init(0.5, 0), .init(1, 0),
                .init(0, 0.5), .init(0.5, 0.5), .init(1, 0.5),
                .init(0, 1), .init(0.5, 1), .init(1, 1)
            ],
            colors: (0 ..< 9).map { idx in
                let isFocal = idx == 4
                return Color(
                    hue: (normalized + Double(idx) / 9 * hueSpread).truncatingRemainder(dividingBy: 1),
                    saturation: 0.50,
                    brightness: isFocal ? 0.85 : 0.72
                )
            }
        )
    }

    // MARK: - Motion tracking

    private func startMotionTracking() {
        guard hasFoilEffect else { return }
        #if !targetEnvironment(simulator)
        guard motionManager.isDeviceMotionAvailable else { return }
        // Callback runs on .main OperationQueue; MainActor.assumeIsolated makes the
        // @State mutations explicit under Swift 6 strict isolation.
        motionManager.startDeviceMotionUpdates(to: .main) { motion, _ in
            guard let motion else { return }
            MainActor.assumeIsolated {
                let maxDeg = CardTiltConfiguration.maxDegrees
                let newX = max(-maxDeg, min(maxDeg, motion.gravity.y * maxDeg))
                let newY = max(-maxDeg, min(maxDeg, -motion.gravity.x * maxDeg))
                guard abs(newX - tiltX) > CardTiltConfiguration.motionDeadzone
                    || abs(newY - tiltY) > CardTiltConfiguration.motionDeadzone else { return }
                tiltX = newX
                tiltY = newY
            }
        }
        #endif
    }

    private func stopMotionTracking() {
        #if !targetEnvironment(simulator)
        motionManager.stopDeviceMotionUpdates()
        #endif
    }

    // MARK: - Pinch zoom

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .updating($pinchScale) { value, state, _ in state = value }
            .onEnded { value in scale = min(3.0, max(1.0, scale * value)) }
    }

    // MARK: - Tilt drag

    private var tiltDragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                let maxDeg = CardTiltConfiguration.maxDegrees
                tiltY = max(-maxDeg, min(maxDeg, Double(value.translation.width) / CardTiltConfiguration.dragMaxWidth * maxDeg))
                tiltX = max(-maxDeg, min(maxDeg, -Double(value.translation.height) / CardTiltConfiguration.dragMaxHeight * maxDeg))
            }
            .onEnded { _ in
                #if targetEnvironment(simulator)
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    tiltX = 0
                    tiltY = 0
                }
                #endif
                // On device CoreMotion resumes naturally on the next update
            }
    }
}
