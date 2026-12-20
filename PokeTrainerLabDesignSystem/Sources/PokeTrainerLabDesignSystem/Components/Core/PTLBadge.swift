import SwiftUI

public struct PTLBadge: View {
    @Environment(\.appTheme) private var theme
    public let title: String
    public let foreground: Color?
    public let background: Color?
    /// Reserve the height of two text lines even when the title fits on
    /// one. Mosaic cells pass this so a chip that wraps (e.g. a
    /// printings count) never makes its cell taller than its neighbours
    /// and the text wraps instead of truncating with an ellipsis.
    public let reservesTwoLines: Bool

    public init(
        _ title: String,
        foreground: Color? = nil,
        background: Color? = nil,
        reservesTwoLines: Bool = false
    ) {
        self.title = title
        self.foreground = foreground
        self.background = background
        self.reservesTwoLines = reservesTwoLines
    }

    public var body: some View {
        Text(title)
            .font(PTLTypography.badge)
            .multilineTextAlignment(.center)
            .lineLimit(2, reservesSpace: reservesTwoLines)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(foreground ?? theme.palette.accentText)
            .padding(.horizontal, PTLSpacing.xs)
            .padding(.vertical, PTLSpacing.xxs)
            .background(background ?? theme.palette.accentSoft)
            .clipShape(Capsule())
    }
}

#Preview {
    HStack {
        PTLBadge("MEG")
        PTLBadge(
            "MASTER",
            foreground: PTLColors.variantBadgeText,
            background: PTLColors.variantBadgeBackground
        )
    }
    .padding()
}

/// Discreet capsule shared by the ownership and variant badges: a
/// near-opaque surface fill with a hairline border and a soft shadow,
/// so the badge stays legible over card artwork without the loud
/// saturated fill (mint / indigo) it used to carry. The foreground
/// color alone signals the state, paired with icon and count.
struct PTLDiscreetBadgeCapsule: ViewModifier {
    @Environment(\.appTheme) private var theme
    let foreground: Color

    func body(content: Content) -> some View {
        content
            .foregroundStyle(foreground)
            .padding(.horizontal, PTLSpacing.xs)
            .padding(.vertical, PTLSpacing.xxs)
            .background(theme.palette.surface.opacity(0.94), in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(theme.palette.border.opacity(0.7), lineWidth: 0.5)
            }
            .shadow(
                color: PTLColors.shadowInk.opacity(0.12),
                radius: 3,
                x: 0,
                y: 1
            )
    }
}

extension View {
    func ptlDiscreetBadgeCapsule(foreground: Color) -> some View {
        modifier(PTLDiscreetBadgeCapsule(foreground: foreground))
    }
}
