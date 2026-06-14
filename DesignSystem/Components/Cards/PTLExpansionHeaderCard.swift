import SwiftUI

struct PTLExpansionHeaderCard: View {
    let title: String
    let abbreviation: String
    let recordsCount: Int
    var logoURL: URL?
    var symbolURL: URL?

    var body: some View {
        HStack(alignment: .center, spacing: PTLSpacing.md) {
            leadingIcon

            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                if let logoURL {
                    CachedAsyncImage(url: logoURL) { phase in
                        if case let .success(image) = phase {
                            image.resizable().scaledToFit()
                        } else {
                            titleText
                        }
                    }
                    .frame(maxHeight: 36)
                } else {
                    titleText
                }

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

    private var titleText: some View {
        Text(title)
            .font(.title3.weight(.bold))
            .foregroundStyle(PTLColors.primaryText)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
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

            if let symbolURL {
                CachedAsyncImage(url: symbolURL) { phase in
                    if case let .success(image) = phase {
                        image.resizable().scaledToFit().padding(PTLSpacing.xs)
                    } else {
                        symbolPlaceholder
                    }
                }
            } else {
                symbolPlaceholder
            }
        }
        .frame(width: 56, height: 56)
    }

    private var symbolPlaceholder: some View {
        Image(systemName: "rectangle.stack.fill")
            .font(.title2.weight(.semibold))
            .foregroundStyle(PTLColors.iconTileForeground)
    }
}

#Preview {
    PTLExpansionHeaderCard(
        title: "Megaevoluzione - Chaos Rising",
        abbreviation: "CRI",
        recordsCount: 122
    )
    .padding()
}
