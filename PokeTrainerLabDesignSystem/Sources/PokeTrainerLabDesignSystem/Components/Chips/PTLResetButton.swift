import SwiftUI

public struct PTLResetButton: View {
    @Environment(\.appTheme) private var appTheme
    public let title: String
    public let action: () -> Void

    public init(
        title: String = "Reset filtri",
        action: @escaping () -> Void
    ) {
        self.title = title
        self.action = action
    }

    public var body: some View {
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
