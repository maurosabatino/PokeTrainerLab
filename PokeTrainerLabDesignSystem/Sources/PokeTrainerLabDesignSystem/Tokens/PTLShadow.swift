import SwiftUI

/// Soft diffuse shadows (theme shadow ink at low opacity, radius
/// 16-24) instead of hard borders. `color` is the Studio ink for
/// callers without a theme in scope; `ptlShadow` re-inks the same
/// opacity with the active theme's `palette.shadowInk`.
public struct PTLShadow {
    public let color: Color
    public let opacity: Double
    public let radius: CGFloat
    public let x: CGFloat
    public let y: CGFloat

    public init(color: Color, opacity: Double = 0.08, radius: CGFloat, x: CGFloat, y: CGFloat) {
        self.color = color
        self.opacity = opacity
        self.radius = radius
        self.x = x
        self.y = y
    }

    /// No shadow at all: `ptlShadow` skips the modifier entirely, so
    /// a surface that already carries the artwork shadow (mosaic
    /// cells, slice I/J) pays no second offscreen pass.
    public static let none = PTLShadow(
        color: PTLColors.shadowInk.opacity(0),
        opacity: 0,
        radius: 0,
        x: 0,
        y: 0
    )

    public static let card = PTLShadow(
        color: PTLColors.shadowInk.opacity(0.08),
        opacity: 0.08,
        radius: 20,
        x: 0,
        y: 8
    )

    public static let subtle = PTLShadow(
        color: PTLColors.shadowInk.opacity(0.06),
        opacity: 0.06,
        radius: 16,
        x: 0,
        y: 6
    )

    /// Per-cell shadow for scrolling grids: a wide blur radius forces
    /// an offscreen pass per cell, so grid cells keep a tight radius
    /// and rely on their border/background for separation (performance
    /// audit 2026-12-19). Single surfaces keep `.subtle`/`.card`.
    public static let gridCell = PTLShadow(
        color: PTLColors.shadowInk.opacity(0.05),
        opacity: 0.05,
        radius: 4,
        x: 0,
        y: 2
    )

    /// Pressed/raised interactive surfaces.
    public static let elevated = PTLShadow(
        color: PTLColors.shadowInk.opacity(0.12),
        opacity: 0.12,
        radius: 24,
        x: 0,
        y: 12
    )

    /// Floating elements such as the tab bar.
    public static let floating = PTLShadow(
        color: PTLColors.shadowInk.opacity(0.14),
        opacity: 0.14,
        radius: 24,
        x: 0,
        y: 10
    )
}
