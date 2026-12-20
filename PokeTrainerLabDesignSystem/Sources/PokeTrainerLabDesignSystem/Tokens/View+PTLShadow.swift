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

    /// "3D" shadow for card artwork in mosaic cells, so the card
    /// reads as a physical object lifted off the surface. This
    /// replaces the old colored frame around owned cards: ownership
    /// raises the card (`elevated`) instead of painting a green
    /// border around it, and the discreet ownership badge carries
    /// the exact count.
    ///
    /// Deliberately ONE shadow layer: each `.shadow` is an offscreen
    /// render pass per visible cell, and the previous two-layer
    /// version doubled that cost across every scrolling grid —
    /// a freeze contributor in Release. One tight shadow keeps the
    /// lift at half the passes.
    func ptlCardArtworkShadow(elevated: Bool = false) -> some View {
        self.shadow(
            color: PTLColors.shadowInk.opacity(elevated ? 0.28 : 0.18),
            radius: elevated ? 6 : 4,
            x: 0,
            y: elevated ? 4 : 2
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
