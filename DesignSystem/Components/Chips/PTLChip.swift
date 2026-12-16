import SwiftUI

struct PTLChip: View {
    @Environment(\.appTheme) private var appTheme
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
        isSelected ? PTLColors.accent(for: appTheme) : PTLColors.primaryText
    }

    private var backgroundColor: Color {
        isSelected ? appTheme.palette.tint : Color(.secondarySystemFill)
    }

    private var borderColor: Color {
        isSelected ? PTLColors.accent(for: appTheme).opacity(0.25) : Color.clear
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
