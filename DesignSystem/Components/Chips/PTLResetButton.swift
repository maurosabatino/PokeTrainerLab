import SwiftUI

struct PTLResetButton: View {
    let title: String
    let action: () -> Void

    init(
        title: String = "Reset filtri",
        action: @escaping () -> Void
    ) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(PTLColors.accent)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    PTLResetButton(action: {})
        .padding()
}
