import SwiftUI

struct PTLSkeletonCard: View {
    var body: some View {
        PTLCardContainer(
            padding: PTLSpacing.md,
            cornerRadius: PTLCornerRadius.xl,
            background: PTLColors.cardBackground
        ) {
            HStack(spacing: PTLSpacing.md) {
                RoundedRectangle(cornerRadius: PTLCornerRadius.md)
                    .fill(PTLColors.unselectedChipBackground)
                    .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                        .fill(PTLColors.unselectedChipBackground)
                        .frame(height: 18)

                    RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                        .fill(PTLColors.unselectedChipBackground)
                        .frame(width: 160, height: 14)
                }

                Spacer()
            }
            .redacted(reason: .placeholder)
        }
    }
}

#Preview {
    VStack {
        PTLSkeletonCard()
        PTLSkeletonCard()
        PTLSkeletonCard()
    }
    .padding()
}
