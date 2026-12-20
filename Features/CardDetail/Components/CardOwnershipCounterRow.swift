import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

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
                .foregroundStyle(appTheme.palette.textPrimary)

            Spacer()

            // Native Stepper (Foto/Settings pattern): immediate copy
            // editing with system repeat, accessibility and Glass.
            Stepper(
                value: Binding(
                    get: { copiesCount },
                    set: { newValue in
                        if newValue > copiesCount {
                            onIncrement()
                        } else if newValue < copiesCount {
                            onDecrement()
                        }
                    }
                ),
                in: 0...999
            ) {
                Text(copiesCount, format: .number)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(appTheme.palette.textPrimary)
                    .frame(minWidth: 28)
                    .accessibilityLabel(
                        L10n.Common.Accessibility.ownedCopies(
                            name: title, count: copiesCount
                        )
                    )
            }
            .fixedSize()
            .overlay(alignment: .topTrailing) {
                if isUpdating {
                    ProgressView()
                        .controlSize(.mini)
                        .offset(x: 6, y: -6)
                        .accessibilityLabel(L10n.Common.loading)
                }
            }
            .tint(appTheme.palette.accent(for: appTheme))
        }
        .padding(.vertical, PTLSpacing.xs)
        .sensoryFeedback(.impact(weight: .light), trigger: copiesCount)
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
