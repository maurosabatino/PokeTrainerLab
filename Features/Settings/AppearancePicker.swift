import SwiftUI

struct AppearancePicker: View {
    @Bindable var appearance: AppAppearance

    var body: some View {
        ForEach(AppTheme.allCases, id: \.self) { theme in
            Button {
                appearance.theme = theme
            } label: {
                HStack(spacing: PTLSpacing.md) {
                    ThemePreview(theme: theme)
                        .frame(width: 62, height: 80)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                        Text(verbatim: theme.name)
                            .font(.headline)
                            .foregroundStyle(PTLColors.primaryText)
                        Text(theme.description)
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: PTLSpacing.xs)
                    Image(systemName: appearance.theme == theme ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(appearance.theme == theme ? theme.palette.accent : PTLColors.secondaryText)
                }
                .padding(.vertical, PTLSpacing.xs)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(appearance.theme == theme ? [.isSelected] : [])
        }
        .sensoryFeedback(.selection, trigger: appearance.theme)
    }
}

private struct ThemePreview: View {
    let theme: AppTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: theme.systemImage)
                .font(.caption2)
                .foregroundStyle(theme.palette.accent)
            RoundedRectangle(cornerRadius: 5)
                .fill(theme.palette.hero)
                .frame(height: theme == .album ? 28 : 20)
            if theme == .album {
                HStack(spacing: 4) {
                    tile
                    tile
                }
            } else {
                tile
                tile
            }
        }
        .padding(8)
        .background(theme.palette.background, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(PTLColors.cardBorder, lineWidth: 0.5) }
    }

    private var tile: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(theme.palette.tint)
            .frame(height: theme == .album ? 18 : 7)
    }
}

#Preview {
    List { AppearancePicker(appearance: AppAppearance(preferences: UserDefaults(suiteName: "appearance-preview") ?? .standard)) }
}
