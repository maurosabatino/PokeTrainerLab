import SwiftUI

public struct PTLSettingsSectionCard<Content: View>: View {
    @Environment(\.appTheme) private var appTheme
    public let systemImage: String
    public let title: String
    public let subtitle: String
    @ViewBuilder let content: Content

    public init(systemImage: String, title: String, subtitle: String, @ViewBuilder content: () -> Content) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HStack(alignment: .top, spacing: PTLSpacing.md) {
                icon

                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    Text(title)
                        .font(PTLTypography.headline)
                        .foregroundStyle(appTheme.palette.textPrimary)

                    Text(subtitle)
                        .font(PTLTypography.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(background: appTheme.palette.surface, cornerRadius: appTheme.cornerRadius)
    }

    private var icon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                .fill(appTheme.palette.accentSoft)

            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(appTheme.palette.accentText)
        }
        .frame(width: 52, height: 52)
    }
}

#Preview {
    PTLSettingsSectionCard(
        systemImage: "eye",
        title: "Vista",
        subtitle: "Scegli come leggere il raccoglitore di questa espansione."
    ) {
        Text(verbatim: "Anteprima")
    }
    .padding()
}
