import SwiftUI

/// Theme-aware shadow: the preset's opacity re-inked with the active
/// theme's `palette.shadowInk`, so shadows warm/cool with the theme
/// instead of staying Studio ink.
private struct PTLShadowModifier: ViewModifier {
    @Environment(\.appTheme) private var appTheme
    let shadow: PTLShadow

    @ViewBuilder
    func body(content: Content) -> some View {
        // `.none` must not even install the shadow modifier: a
        // zero-radius shadow still costs a compositing pass per
        // cell while scrolling (slice J).
        if shadow.opacity > 0 {
            content.shadow(
                color: appTheme.palette.shadowInk.opacity(shadow.opacity),
                radius: shadow.radius,
                x: shadow.x,
                y: shadow.y
            )
        } else {
            content
        }
    }
}

/// Theme-aware card surface: background as passed, corner radius from
/// the active theme unless the caller pins one.
private struct PTLCardSurfaceModifier: ViewModifier {
    @Environment(\.appTheme) private var appTheme
    let background: Color
    let cornerRadius: CGFloat?
    let shadow: PTLShadow

    func body(content: Content) -> some View {
        content
            .background(
                background,
                in: RoundedRectangle(cornerRadius: cornerRadius ?? appTheme.cornerRadius)
            )
            .ptlShadow(shadow)
    }
}

public extension View {
    func ptlShadow(_ shadow: PTLShadow) -> some View {
        modifier(PTLShadowModifier(shadow: shadow))
    }

    /// The single shadow a mosaic cell may carry (slice I): one tight
    /// pass under the artwork, so the card reads as a physical object
    /// lifted off the surface without stacking offscreen passes per
    /// cell while scrolling. This replaces the old colored frame
    /// around owned cards: ownership raises the card (`elevated`)
    /// instead of painting a green border around it, and the discreet
    /// ownership badge carries the exact count. Mosaic cells add no
    /// surface shadow under this one, and the info overlay / badges
    /// carry none either. The ink follows the active theme.
    func ptlCardArtworkShadow(elevated: Bool = false) -> some View {
        modifier(PTLCardArtworkShadowModifier(elevated: elevated))
    }

    /// Card surface: rounded shape, soft theme-ink shadow, no hard
    /// border. Corner radius defaults to the active theme's card
    /// radius; scrolling grid cells pass `.gridCell` for the
    /// tight-radius shadow, single surfaces keep `.subtle`/`.card`.
    func ptlCardSurface(
        background: Color,
        cornerRadius: CGFloat? = nil,
        shadow: PTLShadow = .subtle
    ) -> some View {
        modifier(PTLCardSurfaceModifier(
            background: background,
            cornerRadius: cornerRadius,
            shadow: shadow
        ))
    }
}

private struct PTLCardArtworkShadowModifier: ViewModifier {
    @Environment(\.appTheme) private var appTheme
    let elevated: Bool

    func body(content: Content) -> some View {
        content.shadow(
            color: appTheme.palette.shadowInk.opacity(elevated ? 0.20 : 0.13),
            radius: elevated ? 6 : 4,
            x: 0,
            y: elevated ? 4 : 2
        )
    }
}
