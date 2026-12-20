import SwiftUI

/// Card-grid loading placeholder matching the artwork-first mosaic
/// geometry (`PTLCardGridLayout`): same columns, gutters and cell
/// height as the loaded grid, info bars floating where the discreet
/// overlay will land, so nothing jumps when cards arrive. One
/// `PTLShimmer` sweep over the whole grid (static under Reduce
/// Motion), never a spinner.
public struct PTLCardSkeletonGrid: View {
    @Environment(\.appTheme) private var appTheme

    public init() {}

    public var body: some View {
        LazyVGrid(
            columns: PTLCardGridLayout.columns,
            spacing: PTLCardGridLayout.rowSpacing
        ) {
            ForEach(0 ..< 12, id: \.self) { _ in
                RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius)
                    .fill(appTheme.palette.accentSoft)
                    .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
                    .overlay(alignment: .bottom) {
                        PTLCardGridInfoOverlay {
                            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                                RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                                    .fill(appTheme.palette.surfaceMuted)
                                    .frame(height: 12)
                                RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                                    .fill(appTheme.palette.surfaceMuted)
                                    .frame(width: 72, height: 10)
                            }
                        }
                    }
                    .redacted(reason: .placeholder)
            }
        }
        .ptlShimmer()
    }
}

#Preview {
    ScrollView {
        PTLCardSkeletonGrid()
            .padding()
    }
}
