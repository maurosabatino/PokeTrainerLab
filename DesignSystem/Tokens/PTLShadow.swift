import SwiftUI

/// Soft cold shadows (ink `#17233B` at low opacity, radius 16-24).
/// Studio pulito uses diffuse shadows instead of hard borders.
struct PTLShadow {
    let color: Color
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat

    static let card = PTLShadow(
        color: PTLColors.shadowInk.opacity(0.08),
        radius: 20,
        x: 0,
        y: 8
    )

    static let subtle = PTLShadow(
        color: PTLColors.shadowInk.opacity(0.06),
        radius: 16,
        x: 0,
        y: 6
    )

    /// Pressed/raised interactive surfaces.
    static let elevated = PTLShadow(
        color: PTLColors.shadowInk.opacity(0.12),
        radius: 24,
        x: 0,
        y: 12
    )

    /// Floating elements such as the tab bar.
    static let floating = PTLShadow(
        color: PTLColors.shadowInk.opacity(0.14),
        radius: 24,
        x: 0,
        y: 10
    )
}
