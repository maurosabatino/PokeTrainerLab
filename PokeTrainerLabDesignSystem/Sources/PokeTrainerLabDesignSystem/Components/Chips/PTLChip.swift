import SwiftUI

public struct PTLChip: View {
    @Environment(\.appTheme) private var appTheme
    public let title: String
    public let isSelected: Bool
    public let action: () -> Void

    public init(title: String, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        styledButton
            .buttonBorderShape(.capsule)
            .controlSize(.regular)
            .frame(minHeight: 44)
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            .sensoryFeedback(.selection, trigger: isSelected)
    }

    private var button: some View {
        Button(action: action) {
            Text(title)
                .font(PTLTypography.chip)
                .frame(minHeight: 34)
        }
    }

    @ViewBuilder
    private var styledButton: some View {
        if isSelected {
            button.ptlProminentButtonStyle()
                .tint(appTheme.palette.accent)
        } else {
            button.buttonStyle(.glass)
        }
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
