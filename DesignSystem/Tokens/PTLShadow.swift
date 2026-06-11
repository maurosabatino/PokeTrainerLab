import SwiftUI

struct PTLShadow {
    let color: Color
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat

    static let card = PTLShadow(
        color: Color.black.opacity(0.08),
        radius: 12,
        x: 0,
        y: 6
    )

    static let subtle = PTLShadow(
        color: Color.black.opacity(0.04),
        radius: 8,
        x: 0,
        y: 4
    )
}
