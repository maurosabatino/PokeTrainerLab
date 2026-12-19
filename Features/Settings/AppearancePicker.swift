import SwiftUI
import PokeTrainerLabDesignSystem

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
                            .font(PTLTypography.headline)
                            .foregroundStyle(PTLColors.primaryText)
                        Text(theme.description)
                            .font(PTLTypography.caption)
                            .foregroundStyle(PTLColors.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: PTLSpacing.xs)
                    Image(systemName: appearance.theme == theme ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(appearance.theme == theme ? theme.palette.accentText : PTLColors.secondaryText)
                }
                .frame(minHeight: 44)
                .padding(.vertical, PTLSpacing.xs)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(appearance.theme == theme ? [.isSelected, .isButton] : [.isButton])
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
                .foregroundStyle(theme.palette.accentText)
            RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                .fill(theme.palette.hero)
                .frame(height: 22)
            tile
            tile
        }
        .padding(8)
        .background(theme.palette.background, in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile))
        .overlay {
            RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                .strokeBorder(theme.palette.border, lineWidth: 0.5)
        }
    }

    private var tile: some View {
        RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
            .fill(theme.palette.accentSoft)
            .frame(height: 10)
    }
}

#Preview {
    List { AppearancePicker(appearance: AppAppearance(preferences: UserDefaults(suiteName: "appearance-preview") ?? .standard)) }
}
