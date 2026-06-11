import SwiftUI

struct PTLBadge: View {
    let title: String
    let foreground: Color
    let background: Color

    init(
        _ title: String,
        foreground: Color = PTLColors.accent,
        background: Color = PTLColors.selectedChipBackground
    ) {
        self.title = title
        self.foreground = foreground
        self.background = background
    }

    var body: some View {
        Text(title)
            .font(.caption.weight(.bold))
            .foregroundStyle(foreground)
            .padding(.horizontal, PTLSpacing.xs)
            .padding(.vertical, PTLSpacing.xxs)
            .background(background)
            .clipShape(Capsule())
    }
}

#Preview {
    HStack {
        PTLBadge("MEG")
        PTLBadge(
            "MASTER",
            foreground: PTLColors.variantBadgeText,
            background: PTLColors.variantBadgeBackground
        )
    }
    .padding()
}
