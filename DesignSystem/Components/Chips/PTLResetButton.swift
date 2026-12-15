import SwiftUI

struct PTLResetButton: View {
    @Environment(\.appTheme) private var appTheme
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
                .foregroundStyle(PTLColors.accent(for: appTheme))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    PTLResetButton(action: {})
        .padding()
}
