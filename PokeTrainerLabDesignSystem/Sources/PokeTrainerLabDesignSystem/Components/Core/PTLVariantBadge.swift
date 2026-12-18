import SwiftUI

public struct PTLVariantBadge: View {
    public let count: Int

    public var body: some View {
        HStack(spacing: PTLSpacing.xxs) {
            Image(systemName: "sparkles")
                .font(.caption2.weight(.bold))

            Text(count, format: .number)
                .font(PTLTypography.badge)
        }
        .foregroundStyle(PTLColors.variantBadgeText)
        .padding(.horizontal, PTLSpacing.xs)
        .padding(.vertical, PTLSpacing.xxs)
        .background(PTLColors.variantBadgeBackground)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .strokeBorder(PTLColors.badgeStroke, lineWidth: 1)
        }
    }
}

#Preview {
    PTLVariantBadge(count: 2)
        .padding()
}

public extension PTLVariantBadge {
    init(count: Int) { self.count = count }
}
