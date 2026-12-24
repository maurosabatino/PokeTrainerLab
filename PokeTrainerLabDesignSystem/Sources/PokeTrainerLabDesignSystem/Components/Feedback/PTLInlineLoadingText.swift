import SwiftUI

public struct PTLInlineLoadingText: View {
    @Environment(\.appTheme) private var appTheme
    public let text: String

    public init(text: String) { self.text = text }

    public var body: some View {
        HStack(spacing: PTLSpacing.xs) {
            ProgressView()
                .scaleEffect(0.7)

            Text(text)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }
}

#Preview {
    PTLInlineLoadingText(text: "Aggiornamento metadata...")
        .padding()
}
