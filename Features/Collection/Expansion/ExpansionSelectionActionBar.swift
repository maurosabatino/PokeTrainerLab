import SwiftUI
import PokeTrainerLabDesignSystem

struct ExpansionSelectionActionBar: View {
    let selectedCount: Int
    let isApplying: Bool
    let onAddToCollection: () -> Void

    var body: some View {
        HStack(spacing: PTLSpacing.md) {
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(selectionText)
                    .font(.headline)
                    .foregroundStyle(PTLColors.primaryText)

                Text(L10n.Collection.selectionInstruction)
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }

            Spacer()

            Button(action: onAddToCollection) {
                if isApplying {
                    ProgressView()
                } else {
                    Label(L10n.Collection.Expansion.add, systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedCount == 0 || isApplying)
        }
        .padding(PTLSpacing.md)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.xl))
        .padding(.horizontal, PTLSpacing.md)
        .padding(.bottom, PTLSpacing.sm)
    }

    private var selectionText: String {
        if selectedCount == 1 {
            return "1 selezionata"
        }

        return "\(selectedCount) selezionate"
    }
}

#Preview {
    ExpansionSelectionActionBar(
        selectedCount: 3,
        isApplying: false,
        onAddToCollection: {}
    )
}
