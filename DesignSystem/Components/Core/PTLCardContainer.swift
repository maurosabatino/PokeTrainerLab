import SwiftUI

struct PTLCardContainer<Content: View>: View {
    private let padding: CGFloat
    private let cornerRadius: CGFloat
    private let background: Color
    private let content: Content

    init(
        padding: CGFloat = PTLSpacing.md,
        cornerRadius: CGFloat = PTLCornerRadius.lg,
        background: Color = PTLColors.cardBackground,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.background = background
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}
