import SwiftUI

public struct PTLExpansionHeaderCard: View {
    public let title: String
    public let abbreviation: String
    public let recordsCount: Int
    /// Logo candidates in fallback order (localised, English,
    /// symbol, …); the pipeline tries them in order.
    public var logoURLs: [URL]
    public var symbolURL: URL?

    public var body: some View {
        HStack(alignment: .center, spacing: PTLSpacing.md) {
            leadingIcon

            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                if !logoURLs.isEmpty {
                    CachedAsyncImage(urls: logoURLs, bucket: .thumbnail) { phase in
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
        .background(cardBackground, in: RoundedRectangle(cornerRadius: PTLCornerRadius.card))
        .ptlShadow(.subtle)
    }

    private var titleText: some View {
        Text(title)
            .font(PTLTypography.title3)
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
            RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                .fill(PTLColors.iconTileBackground)

            if let symbolURL {
                CachedAsyncImage(url: symbolURL, bucket: .thumbnail) { phase in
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

public extension PTLExpansionHeaderCard {
    init(title: String, abbreviation: String, recordsCount: Int, logoURLs: [URL] = [], symbolURL: URL? = nil) {
        self.title = title
        self.abbreviation = abbreviation
        self.recordsCount = recordsCount
        self.logoURLs = logoURLs
        self.symbolURL = symbolURL
    }
}
