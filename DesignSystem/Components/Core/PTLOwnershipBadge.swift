import SwiftUI

struct PTLOwnershipBadge: View {
    let copiesCount: Int

    var body: some View {
        HStack(spacing: PTLSpacing.xxs) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption2.weight(.bold))

            Text(copiesCount, format: .number)
                .font(.caption.weight(.bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, PTLSpacing.xs)
        .padding(.vertical, PTLSpacing.xxs)
        .background(PTLColors.success)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
        }
    }
}

#Preview {
    PTLOwnershipBadge(copiesCount: 2)
        .padding()
}
