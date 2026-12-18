import SwiftUI

public struct PTLCardSkeletonGrid: View {
    private let columns = [
        GridItem(.adaptive(minimum: 108), spacing: PTLSpacing.md)
    ]

    public var body: some View {
        LazyVGrid(columns: columns, spacing: PTLSpacing.lg) {
            ForEach(0 ..< 12, id: \.self) { _ in
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    RoundedRectangle(cornerRadius: PTLCornerRadius.gridCard)
                        .fill(PTLColors.cardSlotPlaceholderBackground)
                        .aspectRatio(0.716, contentMode: .fit)

                    RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                        .fill(PTLColors.unselectedChipBackground)
                        .frame(height: 14)

                    RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                        .fill(PTLColors.unselectedChipBackground)
                        .frame(width: 72, height: 12)
                }
                .redacted(reason: .placeholder)
            }
        }
    }
}

#Preview {
    ScrollView {
        PTLCardSkeletonGrid()
            .padding()
    }
}

public extension PTLCardSkeletonGrid {
    init() {}
}
