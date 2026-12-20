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
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            logo
                .frame(maxWidth: .infinity)
                .frame(height: PTLCardGridLayout.setLogoHeight)
                .padding(PTLSpacing.xxs)
                .background(
                    theme.palette.accentSoft,
                    in: RoundedRectangle(cornerRadius: theme.gridCardRadius)
                )

            // Reserved lines instead of a fixed minHeight: same
            // height for every set cell, and it scales with
            // Dynamic Type.
            VStack(alignment: .leading, spacing: 1) {
                Text(summary.cardSet.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.palette.textPrimary)
                    .lineLimit(2, reservesSpace: true)
                Text(verbatim: summary.cardSet.secondaryName ?? " ")
                    .font(.caption2)
                    .foregroundStyle(theme.palette.textSecondary)
                    .lineLimit(1, reservesSpace: true)
                    .opacity(summary.cardSet.secondaryName == nil ? 0 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            Text(verbatim: "\(owned) / \(total)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(theme.palette.textSecondary)

            ProgressView(value: completion)
                .tint(theme.palette.accent)
        }
        .padding(PTLSpacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Flat surface, no shadow: mosaic cells carry at most the
        // single artwork shadow, and a set logo is not card artwork.
        .background(
            theme.palette.surface,
            in: RoundedRectangle(cornerRadius: theme.cornerRadius)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.cardSet.displayName), \(owned) / \(total)")
    }

    private var logo: some View {
        SetBrandingView(cardSet: summary.cardSet)
    }
}
