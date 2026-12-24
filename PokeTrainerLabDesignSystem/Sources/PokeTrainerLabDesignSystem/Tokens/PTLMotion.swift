import SwiftUI

/// Micro-animation tokens. Every animation in the design system goes
/// through these values and is disabled under Reduce Motion: motion is
/// decoration, never information.
public enum PTLMotion {
    public static let quick = Animation.easeOut(duration: 0.18)
    public static let standard = Animation.spring(response: 0.32, dampingFraction: 0.86)
    public static let gentle = Animation.easeInOut(duration: 0.28)

    public static func animation(_ base: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : base
    }
}

public extension View {
    /// Animates `value` changes unless Reduce Motion is on.
    func ptlAnimation<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(PTLMotionModifier(animation: animation, value: value))
    }
}

private struct PTLMotionModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V

    func body(content: Content) -> some View {
        content.animation(
            PTLMotion.animation(animation, reduceMotion: reduceMotion),
            value: value
        )
    }
}

/// Pressed-state feedback for card-like buttons: slight scale + dim,
/// no scale under Reduce Motion. Minimum target sizes are unchanged.
public struct PTLPressedButtonStyle: ButtonStyle {
    public init() {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(
                PTLMotion.animation(PTLMotion.quick, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}
