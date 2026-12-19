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
    /// Scrolling grid cells pass `.gridCell` for the tight-radius
    /// shadow; single surfaces keep the default `.subtle`.
    func ptlCardSurface(
        background: Color,
        cornerRadius: CGFloat = PTLCornerRadius.card,
        shadow: PTLShadow = .subtle
    ) -> some View {
        self
            .background(background, in: RoundedRectangle(cornerRadius: cornerRadius))
            .ptlShadow(shadow)
    }
}
