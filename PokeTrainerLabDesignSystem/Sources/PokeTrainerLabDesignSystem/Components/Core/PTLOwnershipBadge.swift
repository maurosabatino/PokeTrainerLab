import SwiftUI

/// Owned-copies badge: checkmark and count in a discreet surface
/// capsule (see `PTLDiscreetBadgeCapsule`). State is never color
/// alone: the checkmark and the number carry the meaning.
public struct PTLOwnershipBadge: View {
    @Environment(\.appTheme) private var theme

    public let copiesCount: Int

    public init(copiesCount: Int) { self.copiesCount = copiesCount }

    public var body: some View {
        HStack(spacing: PTLSpacing.xxs) {
            Image(systemName: "checkmark")
                .font(.caption2.weight(.bold))

            Text(copiesCount, format: .number)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
        }
        .ptlDiscreetBadgeCapsule(foreground: theme.palette.successText)
    }
}

#Preview {
    PTLOwnershipBadge(copiesCount: 2)
        .padding()
}
