import PokeTrainerLabDomain
import SwiftUI

struct CardOwnershipCounterRow: View {
    @Environment(\.appTheme) private var appTheme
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
            .foregroundStyle(copiesCount > 0 ? PTLColors.accent(for: appTheme) : PTLColors.secondaryText.opacity(0.35))
            .disabled(copiesCount == 0 || isUpdating)
            .accessibilityLabel("Rimuovi copia di \(title)")

            Text(copiesCount, format: .number)
                .font(.headline.monospacedDigit())
                .foregroundStyle(PTLColors.primaryText)
                .frame(minWidth: 28)

            Button(action: onIncrement) {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .foregroundStyle(PTLColors.accent(for: appTheme))
            .disabled(isUpdating)
            .accessibilityLabel("Aggiungi copia di \(title)")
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
