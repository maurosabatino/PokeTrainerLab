import SwiftUI

public struct PTLSettingsSectionCard<Content: View>: View {
    public let systemImage: String
    public let title: String
    public let subtitle: String
    @ViewBuilder let content: Content

    public var body: some View {
        HStack(alignment: .top, spacing: PTLSpacing.md) {
            icon

            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    Text(title)
                        .font(PTLTypography.headline)
                        .foregroundStyle(PTLColors.primaryText)

                    Text(subtitle)
                        .font(PTLTypography.subheadline)
                        .foregroundStyle(PTLColors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                content
            }
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(background: PTLColors.surface)
    }

    private var icon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                .fill(PTLColors.iconTileBackground)

            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(PTLColors.iconTileForeground)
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

public extension PTLSettingsSectionCard {
    init(systemImage: String, title: String, subtitle: String, @ViewBuilder content: () -> Content) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }
}
