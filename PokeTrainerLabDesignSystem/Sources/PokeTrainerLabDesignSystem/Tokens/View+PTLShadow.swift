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

    /// Layered "3D" shadow for card artwork in mosaic cells: a tight
    /// contact shadow plus a softer ambient one, so the card reads as
    /// a physical object lifted off the surface. This replaces the old
    /// colored frame around owned cards: ownership raises the card
    /// (`elevated`) instead of painting a green border around it, and
    /// the discreet ownership badge carries the exact count. Radii
    /// stay tight for scrolling grids (see `PTLShadow.gridCell`).
    func ptlCardArtworkShadow(elevated: Bool = false) -> some View {
        self
            .shadow(
                color: PTLColors.shadowInk.opacity(elevated ? 0.22 : 0.14),
                radius: 2,
                x: 0,
                y: 1
            )
            .shadow(
                color: PTLColors.shadowInk.opacity(elevated ? 0.16 : 0.09),
                radius: elevated ? 7 : 5,
                x: 0,
                y: elevated ? 5 : 3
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
