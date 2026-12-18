import SwiftUI

public struct PTLChip: View {
    @Environment(\.appTheme) private var appTheme
    public let title: String
    public let isSelected: Bool
    public let action: () -> Void

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(PTLTypography.chip)
                .foregroundStyle(foregroundColor)
                .padding(.horizontal, PTLSpacing.md)
                .frame(minHeight: 44)
                .background(backgroundColor)
                .clipShape(Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(borderColor, lineWidth: 1)
                }
        }
        .buttonStyle(PTLPressedButtonStyle())
        .ptlAnimation(PTLMotion.quick, value: isSelected)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }

    private var foregroundColor: Color {
        isSelected ? appTheme.palette.accentText : appTheme.palette.textPrimary
    }

    private var backgroundColor: Color {
        isSelected ? appTheme.palette.accentSoft : appTheme.palette.surfaceMuted
    }

    private var borderColor: Color {
        isSelected ? appTheme.palette.accent.opacity(0.35) : Color.clear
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

public extension PTLChip {
    init(title: String, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.action = action
    }
}
