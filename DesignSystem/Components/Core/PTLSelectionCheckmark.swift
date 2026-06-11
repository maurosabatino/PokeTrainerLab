import SwiftUI

struct PTLSelectionCheckmark: View {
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
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 24, height: 24)
    }

    private var background: Color {
        isSelected ? PTLColors.accent : Color.white.opacity(0.88)
    }

    private var border: Color {
        isSelected ? PTLColors.accent : PTLColors.secondaryText.opacity(0.35)
    }
}

#Preview {
    HStack {
        PTLSelectionCheckmark(isSelected: false)
        PTLSelectionCheckmark(isSelected: true)
    }
    .padding()
}
