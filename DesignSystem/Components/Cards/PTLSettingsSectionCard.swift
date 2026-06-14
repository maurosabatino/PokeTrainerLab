import SwiftUI

struct PTLSettingsSectionCard<Content: View>: View {
    let systemImage: String
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .top, spacing: PTLSpacing.md) {
            icon

            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    Text(title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(PTLColors.primaryText)

                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(PTLColors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                content
            }
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: PTLCornerRadius.xl)
                .strokeBorder(PTLColors.cardBorder, lineWidth: 1)
        }
    }

    private var icon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PTLCornerRadius.lg)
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
        Picker("Vista", selection: .constant(CollectionDisplayMode.regular)) {
            ForEach(CollectionDisplayMode.allCases, id: \.self) { mode in
                Text(mode.title).tag(mode)
            }
        }
        .pickerStyle(.segmented)
    }
    .padding()
}
