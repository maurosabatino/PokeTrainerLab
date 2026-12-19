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
                .font(PTLTypography.subheadlineSemibold)
                .foregroundStyle(appTheme.palette.accentText)
        }
        .frame(minHeight: 44)
        .buttonStyle(.plain)
    }
}

#Preview {
    PTLResetButton(action: {})
        .padding()
}
