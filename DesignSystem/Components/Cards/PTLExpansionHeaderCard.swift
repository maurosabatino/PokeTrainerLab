import SwiftUI

struct PTLExpansionHeaderCard: View {
    let title: String
    let abbreviation: String
    let recordsCount: Int

    var body: some View {
        HStack(alignment: .center, spacing: PTLSpacing.md) {
            leadingIcon

            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(PTLColors.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: PTLSpacing.xs) {
                    PTLBadge(abbreviation)

                    Text(verbatim: "\(recordsCount) record")
                        .font(.subheadline)
                        .foregroundStyle(PTLColors.secondaryText)
                }
            }

            Spacer()
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: PTLCornerRadius.xl)
                .strokeBorder(PTLColors.cardBorder, lineWidth: 1)
        }
        .ptlShadow(.subtle)
    }

    private var cardBackground: some ShapeStyle {
        LinearGradient(
            colors: [
                PTLColors.binderGradientStart,
                PTLColors.binderGradientEnd,
                PTLColors.cardBackground
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var leadingIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PTLCornerRadius.lg)
                .fill(PTLColors.iconTileBackground)

            Image(systemName: "rectangle.stack.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(PTLColors.iconTileForeground)
        }
        .frame(width: 56, height: 56)
    }
}

#Preview {
    PTLExpansionHeaderCard(
        title: "Megaevoluzione - Equilibrio Perfetto",
        abbreviation: "POR",
        recordsCount: 203
    )
    .padding()
}
