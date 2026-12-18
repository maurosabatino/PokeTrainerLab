import SwiftUI

public struct PTLInlineLoadingText: View {
    public let text: String

    public var body: some View {
        HStack(spacing: PTLSpacing.xs) {
            ProgressView()
                .scaleEffect(0.7)

            Text(text)
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
        }
    }
}

#Preview {
    PTLInlineLoadingText(text: "Aggiornamento metadata...")
        .padding()
}

public extension PTLInlineLoadingText {
    init(text: String) { self.text = text }
}
