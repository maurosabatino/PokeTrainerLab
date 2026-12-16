import SwiftUI

struct PTLSelectionCheckmark: View {
    @Environment(\.appTheme) private var appTheme
    let isSelected: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(background)

            Circle()
                .strokeBorder(border, lineWidth: 1.5)

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(appTheme.palette.background)
            }
        }
        .frame(width: 24, height: 24)
    }

    private var background: Color {
        isSelected ? PTLColors.accent(for: appTheme) : appTheme.palette.surface.opacity(0.88)
    }

    private var border: Color {
        isSelected ? PTLColors.accent(for: appTheme) : PTLColors.secondaryText.opacity(0.35)
    }
}

#Preview {
    HStack {
        PTLSelectionCheckmark(isSelected: false)
        PTLSelectionCheckmark(isSelected: true)
    }
    .padding()
}
