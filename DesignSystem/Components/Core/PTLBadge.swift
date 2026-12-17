import SwiftUI

struct PTLBadge: View {
    @Environment(\.appTheme) private var theme
    let title: String
    let foreground: Color?
    let background: Color?

    init(
        _ title: String,
        foreground: Color? = nil,
        background: Color? = nil
    ) {
        self.title = title
        self.foreground = foreground
        self.background = background
    }

    var body: some View {
        Text(title)
            .font(PTLTypography.badge)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(foreground ?? theme.palette.accentText)
            .padding(.horizontal, PTLSpacing.xs)
            .padding(.vertical, PTLSpacing.xxs)
            .background(background ?? theme.palette.accentSoft)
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
