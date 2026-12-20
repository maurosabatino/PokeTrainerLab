import SwiftUI
import PokeTrainerLabDesignSystem

/// First-load placeholder for the watchlist: shimmer cards shaped
/// like the real watch cards in the current presentation (artwork
/// slot plus essential lines), never a spinner and never the empty
/// state. One shimmer sweep over the whole skeleton, static under
/// Reduce Motion via `ptlShimmer()`.
struct PriceWatchSkeletonView: View {
    @Environment(\.appTheme) private var appTheme

    let layout: PTLCollectionLayout

    var body: some View {
        Group {
            if layout == .grid {
                LazyVGrid(
                    columns: PTLCollectionLayout.gridColumns,
                    spacing: PTLSpacing.sm
                ) {
                    ForEach(0 ..< 6, id: \.self) { _ in
                        skeletonCard
                    }
                }
            } else {
                VStack(spacing: PTLSpacing.md) {
                    ForEach(0 ..< 4, id: \.self) { _ in
                        skeletonRow
                    }
                }
            }
        }
        .ptlShimmer()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.Common.loading)
    }

    private var skeletonCard: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            skeletonShape
                .aspectRatio(0.716, contentMode: .fit)
            skeletonLine(height: 16)
            skeletonLine(height: 12)
            skeletonLine(height: 12)
            skeletonLine(height: 12)
        }
        .padding(PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(
            background: appTheme.palette.surface,
            cornerRadius: appTheme.gridCardRadius,
            shadow: .gridCell
        )
    }

    private var skeletonRow: some View {
        HStack(alignment: .top, spacing: PTLSpacing.md) {
            skeletonShape
                .aspectRatio(0.716, contentMode: .fit)
                .frame(width: 96)
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                skeletonLine(height: 18)
                skeletonLine(height: 12)
                skeletonLine(height: 14)
                skeletonLine(height: 14)
                skeletonLine(height: 14)
            }
            Spacer(minLength: 0)
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(
            background: appTheme.palette.surface,
            cornerRadius: appTheme.gridCardRadius,
            shadow: .gridCell
        )
    }

    private var skeletonShape: some View {
        RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
            .fill(appTheme.palette.accentSoft)
    }

    private func skeletonLine(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
            .fill(appTheme.palette.surfaceMuted)
            .frame(height: height)
    }
}

#Preview {
    ScrollView {
        VStack(spacing: PTLSpacing.md) {
            PriceWatchSkeletonView(layout: .list)
            PriceWatchSkeletonView(layout: .grid)
        }
        .padding()
    }
}
