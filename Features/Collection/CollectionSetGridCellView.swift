import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Compact mosaic cell for a set: logo, name, owned/total counter and
/// completion progress. Used by `CollectionView` in `.grid` layout;
/// the list layout keeps `CollectionSetCardView`.
struct CollectionSetGridCellView: View {
    @Environment(\.appTheme) private var theme
    let summary: CollectionSetSummary

    private var owned: Int {
        summary.ownershipSummary?.ownedRegularSlotsCount ?? 0
    }

    private var total: Int {
        summary.totalCount
    }

    private var completion: Double {
        total > 0 ? min(1, Double(owned) / Double(total)) : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            logo
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .padding(PTLSpacing.xs)
                .background(
                    theme.palette.accentSoft,
                    in: RoundedRectangle(cornerRadius: theme.gridCardRadius)
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(summary.cardSet.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)
                    .lineLimit(2)
                if let secondaryName = summary.cardSet.secondaryName {
                    Text(verbatim: secondaryName)
                        .font(.caption2)
                        .foregroundStyle(PTLColors.secondaryText)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)

            Text(verbatim: "\(owned) / \(total)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(PTLColors.secondaryText)

            ProgressView(value: completion)
                .tint(theme.palette.accent)
        }
        .padding(PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(background: theme.palette.surface, cornerRadius: theme.cornerRadius, shadow: .gridCell)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.cardSet.displayName), \(owned) / \(total)")
    }

    private var logo: some View {
        CachedAsyncImage(urls: summary.cardSet.brandingURLCandidates, bucket: .thumbnail) { phase in
            if case let .success(image) = phase {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: "rectangle.stack")
                    .font(.title2.weight(.ultraLight))
                    .foregroundStyle(theme.palette.accentText.opacity(0.7))
            }
        }
    }
}
