import SwiftUI

struct PTLInlineLoadingText: View {
    let text: String

    var body: some View {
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
