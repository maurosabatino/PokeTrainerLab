import SwiftUI

struct PTLVariantBadge: View {
    let count: Int

    var body: some View {
        HStack(spacing: PTLSpacing.xxs) {
            Image(systemName: "sparkles")
                .font(.caption2.weight(.bold))

            Text(count, format: .number)
                .font(.caption.weight(.bold))
        }
        .foregroundStyle(PTLColors.variantBadgeText)
        .padding(.horizontal, PTLSpacing.xs)
        .padding(.vertical, PTLSpacing.xxs)
        .background(PTLColors.variantBadgeBackground)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
        }
    }
}

#Preview {
    PTLVariantBadge(count: 2)
        .padding()
}
