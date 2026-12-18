import SwiftUI

public struct PTLSkeletonCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmerPhase: CGFloat = -1

    public var body: some View {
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
            .overlay {
                if !reduceMotion {
                    LinearGradient(
                        colors: [.clear, PTLColors.overlayText.opacity(0.18), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .offset(x: shimmerPhase * 320)
                    .allowsHitTesting(false)
                }
            }
            .clipped()
            .task {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                    shimmerPhase = 1
                }
            }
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

public extension PTLSkeletonCard {
    init() {}
}
