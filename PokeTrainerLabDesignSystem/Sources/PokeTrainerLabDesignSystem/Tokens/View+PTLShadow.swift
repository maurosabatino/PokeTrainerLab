import SwiftUI

public extension View {
    func ptlShadow(_ shadow: PTLShadow) -> some View {
        self.shadow(
            color: shadow.color,
            radius: shadow.radius,
            x: shadow.x,
            y: shadow.y
        )
    }

    /// Studio pulito card surface: rounded shape, soft cold shadow,
    /// no hard border. Background defaults to the theme surface.
    func ptlCardSurface(
        background: Color,
        cornerRadius: CGFloat = PTLCornerRadius.card
    ) -> some View {
        self
            .background(background, in: RoundedRectangle(cornerRadius: cornerRadius))
            .ptlShadow(.subtle)
    }
}
