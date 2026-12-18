import SwiftUI

/// Light holo shine for card artwork in grids: a fixed, low-opacity
/// diagonal sheen over the TCGDex card image. Static by design (no
/// gyroscope, no looping animation), clipped by the caller to the card
/// radius, and hidden from accessibility. Never covers text.
public struct PTLHoloShine: ViewModifier {
    @Environment(\.appTheme) private var appTheme

    public func body(content: Content) -> some View {
        content.overlay {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.32),
                    .init(color: PTLColors.overlayText.opacity(0.14), location: 0.5),
                    .init(color: appTheme.palette.accentSoft.opacity(0.10), location: 0.62),
                    .init(color: .clear, location: 0.78)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.overlay)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

public extension View {
    func ptlHoloShine() -> some View {
        modifier(PTLHoloShine())
    }
}

public extension PTLHoloShine {
    init() {}
}
