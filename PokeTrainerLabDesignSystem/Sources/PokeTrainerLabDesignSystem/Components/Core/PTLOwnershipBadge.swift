import SwiftUI

public struct PTLOwnershipBadge: View {
    public let copiesCount: Int

    public var body: some View {
        HStack(spacing: PTLSpacing.xxs) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption2.weight(.bold))

            Text(copiesCount, format: .number)
                .font(.caption.weight(.bold))
        }
        .foregroundStyle(PTLColors.successText)
        .padding(.horizontal, PTLSpacing.xs)
        .padding(.vertical, PTLSpacing.xxs)
        .background(PTLColors.successSoft)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .strokeBorder(PTLColors.badgeStroke, lineWidth: 1)
        }
    }
}

#Preview {
    PTLOwnershipBadge(copiesCount: 2)
        .padding()
}

public extension PTLOwnershipBadge {
    init(copiesCount: Int) { self.copiesCount = copiesCount }
}
