import SwiftUI

struct PTLChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(foregroundColor)
                .padding(.horizontal, PTLSpacing.md)
                .padding(.vertical, PTLSpacing.xs)
                .background(backgroundColor)
                .clipShape(Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(borderColor, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }

    private var foregroundColor: Color {
        isSelected ? PTLColors.accent : PTLColors.primaryText
    }

    private var backgroundColor: Color {
        isSelected ? PTLColors.selectedChipBackground : Color(.secondarySystemFill)
    }

    private var borderColor: Color {
        isSelected ? PTLColors.accent.opacity(0.25) : Color.clear
    }
}

#Preview {
    HStack {
        PTLChip(
            title: "Tutte",
            isSelected: true,
            action: {}
        )

        PTLChip(
            title: "Pokémon",
            isSelected: false,
            action: {}
        )
    }
    .padding()
}
