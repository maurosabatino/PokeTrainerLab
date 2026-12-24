import SwiftUI

public struct PTLCardContainer<Content: View>: View {
    @Environment(\.appTheme) private var appTheme
    private let padding: CGFloat
    private let cornerRadius: CGFloat?
    private let background: Color?
    private let content: Content

    public init(
        padding: CGFloat = PTLSpacing.md,
        cornerRadius: CGFloat? = nil,
        background: Color? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.background = background
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                background ?? appTheme.palette.surface,
                in: RoundedRectangle(cornerRadius: cornerRadius ?? appTheme.cornerRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius ?? appTheme.cornerRadius)
                    .strokeBorder(appTheme.palette.border.opacity(0.55), lineWidth: 1)
            }
            .ptlShadow(.subtle)
    }
}
