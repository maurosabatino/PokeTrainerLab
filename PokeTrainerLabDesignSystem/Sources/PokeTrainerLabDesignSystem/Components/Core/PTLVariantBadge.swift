import SwiftUI

/// Variants-count badge: sparkles and count in a discreet surface
/// capsule (see `PTLDiscreetBadgeCapsule`), accent-tinted to stay
/// distinct from the ownership badge without a saturated fill.
public struct PTLVariantBadge: View {
    @Environment(\.appTheme) private var theme

    public let count: Int

    public init(count: Int) { self.count = count }

    public var body: some View {
        HStack(spacing: PTLSpacing.xxs) {
            Image(systemName: "sparkles")
                .font(.caption2.weight(.semibold))

            Text(count, format: .number)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
        }
        .ptlDiscreetBadgeCapsule(foreground: theme.palette.accentText)
    }
}

#Preview {
    PTLVariantBadge(count: 2)
        .padding()
}
