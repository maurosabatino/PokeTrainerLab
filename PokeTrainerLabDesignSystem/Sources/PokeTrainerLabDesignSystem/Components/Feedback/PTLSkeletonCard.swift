import SwiftUI

/// Content-shaped loading placeholder with the shared `PTLShimmer`
/// sweep (static under Reduce Motion). Stack these for list/section
/// loading instead of showing a spinner.
public struct PTLSkeletonCard: View {
    @Environment(\.appTheme) private var appTheme
    public init() {}

    public var body: some View {
        PTLCardContainer(
            padding: PTLSpacing.md,
            cornerRadius: PTLCornerRadius.xl,
            background: appTheme.palette.surface
        ) {
            HStack(spacing: PTLSpacing.md) {
                RoundedRectangle(cornerRadius: PTLCornerRadius.md)
                    .fill(appTheme.palette.surfaceMuted)
                    .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                        .fill(appTheme.palette.surfaceMuted)
                        .frame(height: 18)

                    RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                        .fill(appTheme.palette.surfaceMuted)
                        .frame(width: 160, height: 14)
                }

                Spacer()
            }
            .redacted(reason: .placeholder)
            .ptlShimmer()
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
