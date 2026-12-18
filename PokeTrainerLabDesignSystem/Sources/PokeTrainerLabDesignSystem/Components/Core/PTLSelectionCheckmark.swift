import SwiftUI

public struct PTLSelectionCheckmark: View {
    @Environment(\.appTheme) private var appTheme
    public let isSelected: Bool

    public var body: some View {
        ZStack {
            Circle()
                .fill(background)

            Circle()
                .strokeBorder(border, lineWidth: 1.5)

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(appTheme.palette.onAccent)
            }
        }
        .frame(width: 24, height: 24)
    }

    private var background: Color {
        isSelected ? appTheme.palette.accent : appTheme.palette.surface.opacity(0.88)
    }

    private var border: Color {
        isSelected ? appTheme.palette.accent : appTheme.palette.textSecondary.opacity(0.35)
    }
}

#Preview {
    HStack {
        PTLSelectionCheckmark(isSelected: false)
        PTLSelectionCheckmark(isSelected: true)
    }
    .padding()
}

public extension PTLSelectionCheckmark {
    init(isSelected: Bool) { self.isSelected = isSelected }
}
