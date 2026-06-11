import SwiftUI

struct CardOwnershipCounterRow: View {
    let title: String
    let copiesCount: Int
    let isUpdating: Bool
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    var body: some View {
        HStack(spacing: PTLSpacing.md) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)

            Spacer()

            Button(action: onDecrement) {
                Image(systemName: "minus.circle.fill")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .foregroundStyle(copiesCount > 0 ? PTLColors.accent : PTLColors.secondaryText.opacity(0.35))
            .disabled(copiesCount == 0 || isUpdating)

            Text("\(copiesCount)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(PTLColors.primaryText)
                .frame(minWidth: 28)

            Button(action: onIncrement) {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .foregroundStyle(PTLColors.accent)
            .disabled(isUpdating)
        }
        .padding(.vertical, PTLSpacing.xs)
    }
}

#Preview {
    VStack {
        CardOwnershipCounterRow(
            title: "Regular",
            copiesCount: 2,
            isUpdating: false,
            onDecrement: {},
            onIncrement: {}
        )

        CardOwnershipCounterRow(
            title: "Reverse",
            copiesCount: 0,
            isUpdating: false,
            onDecrement: {},
            onIncrement: {}
        )
    }
    .padding()
}
