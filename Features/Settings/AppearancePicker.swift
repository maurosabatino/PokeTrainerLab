import SwiftUI
import PokeTrainerLabDesignSystem

/// Theme gallery: a large live preview on top, then the full catalog
/// as tappable mini-UI cards. Tapping a card applies the theme
/// instantly app-wide (the `AppThemeEnvironment` wrappers republish
/// it in the same frame, including inside this sheet) and persists
/// it; hovering a card (pointer/trackpad) previews it in the banner
/// without changing the selection.
struct AppearancePicker: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var appearance: AppAppearance
    @State private var hoveredTheme: AppTheme?

    private var previewedTheme: AppTheme {
        hoveredTheme ?? appearance.theme
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            livePreview
            gallery
            Text(L10n.Appearance.tapToApply)
                .font(PTLTypography.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        .padding(.vertical, PTLSpacing.xs)
        .sensoryFeedback(.selection, trigger: appearance.theme)
    }

    // MARK: - Live preview banner

    private var livePreview: some View {
        let theme = previewedTheme
        return VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HStack(spacing: PTLSpacing.sm) {
                Image(systemName: theme.systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(theme.palette.heroText)
                    .frame(width: 44, height: 44)
                    .background(theme.palette.heroText.opacity(0.16), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(theme.localizedName)
                        .font(PTLTypography.headline)
                        .foregroundStyle(theme.palette.heroText)
                    Text(theme.description)
                        .font(PTLTypography.caption)
                        .foregroundStyle(theme.palette.heroSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: PTLSpacing.xs)
                if theme == appearance.theme {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(theme.palette.heroText)
                        .accessibilityHidden(true)
                }
            }
            .padding(PTLSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PTLGradient.hero(for: theme), in: RoundedRectangle(cornerRadius: theme.cornerRadius))

            HStack(spacing: PTLSpacing.sm) {
                previewTile(theme: theme, systemImage: "rectangle.stack")
                previewTile(theme: theme, systemImage: "square.stack.3d.up")
                previewTile(theme: theme, systemImage: "book.closed")
            }
        }
        .padding(PTLSpacing.sm)
        .background(theme.palette.background, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: theme.cornerRadius)
                .strokeBorder(theme.palette.border, lineWidth: 1)
        }
        .animation(.easeInOut(duration: 0.25), value: previewedTheme)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.Appearance.currentTheme(theme.localizedName))
    }

    private func previewTile(theme: AppTheme, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.palette.accentText)
                .padding(PTLSpacing.xs)
                .background(theme.palette.accentSoft, in: RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
            RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                .fill(theme.palette.surfaceMuted)
                .frame(height: 8)
            RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                .fill(theme.palette.surfaceMuted)
                .frame(width: 36, height: 8)
            Capsule()
                .fill(PTLGradient.accent(for: theme))
                .frame(height: 14)
        }
        .padding(PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.palette.surface, in: RoundedRectangle(cornerRadius: theme.gridCardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: theme.gridCardRadius)
                .strokeBorder(theme.palette.border.opacity(0.7), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Catalog gallery

    private var gallery: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: PTLSpacing.sm) {
            ForEach(AppTheme.allCases, id: \.self) { theme in
                themeCard(theme)
            }
        }
    }

    private var columns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible())]
    }

    private func themeCard(_ theme: AppTheme) -> some View {
        let isSelected = appearance.theme == theme
        return Button {
            appearance.theme = theme
        } label: {
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                ThemeMiniPreview(theme: theme)
                HStack(alignment: .top, spacing: PTLSpacing.xs) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(theme.localizedName)
                            .font(PTLTypography.headline)
                            .foregroundStyle(theme.palette.textPrimary)
                            .multilineTextAlignment(.leading)
                        Text(theme.description)
                            .font(PTLTypography.caption)
                            .foregroundStyle(theme.palette.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? theme.palette.accentText : theme.palette.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(PTLSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
            .background(theme.palette.background, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: theme.cornerRadius)
                    .strokeBorder(
                        isSelected ? theme.palette.accent : theme.palette.border,
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredTheme = hovering ? theme : nil
        }
        .accessibilityLabel(Text(verbatim: "\(theme.localizedName). \(theme.description)"))
        .accessibilityHint(L10n.Appearance.tapToApply)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
    }
}

/// Miniature app UI rendered entirely in one theme's tokens: hero
/// gradient, surface card, accent pill and second-accent swatch, so
/// every catalog entry is distinguishable at a glance in light and
/// dark alike.
private struct ThemeMiniPreview: View {
    let theme: AppTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: theme.systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.palette.heroText)
                RoundedRectangle(cornerRadius: 3)
                    .fill(theme.palette.heroText.opacity(0.55))
                    .frame(width: 44, height: 7)
                Spacer(minLength: 0)
                Circle()
                    .fill(theme.palette.accentSecondary)
                    .frame(width: 10, height: 10)
            }
            .padding(.horizontal, PTLSpacing.xs)
            .frame(height: 34)
            .background(PTLGradient.hero(for: theme), in: RoundedRectangle(cornerRadius: PTLCornerRadius.sm))

            HStack(spacing: 6) {
                tile
                tile
            }
            HStack(spacing: 6) {
                Capsule()
                    .fill(theme.palette.accent)
                    .frame(width: 52, height: 14)
                Capsule()
                    .fill(theme.palette.accentSoft)
                    .frame(width: 36, height: 14)
                Spacer(minLength: 0)
                Circle()
                    .fill(theme.palette.success)
                    .frame(width: 10, height: 10)
            }
        }
        .padding(PTLSpacing.xs)
        .background(theme.palette.surface, in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile))
        .overlay {
            RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                .strokeBorder(theme.palette.border.opacity(0.7), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }

    private var tile: some View {
        VStack(alignment: .leading, spacing: 4) {
            RoundedRectangle(cornerRadius: 3)
                .fill(theme.palette.surfaceMuted)
                .frame(height: 16)
            RoundedRectangle(cornerRadius: 3)
                .fill(theme.palette.surfaceMuted)
                .frame(width: 30, height: 6)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.palette.background, in: RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
    }
}

#Preview("Gallery — Studio") {
    List {
        Section(L10n.Appearance.title) {
            AppearancePicker(
                appearance: AppAppearance(preferences: UserDefaults(suiteName: "appearance-preview") ?? .standard)
            )
        }
    }
}

private struct AppearancePickerTramontoPreview: View {
    @State private var appearance: AppAppearance = {
        let appearance = AppAppearance(
            preferences: UserDefaults(suiteName: "appearance-preview-tramonto") ?? .standard
        )
        appearance.theme = .tramonto
        return appearance
    }()

    var body: some View {
        AppThemeEnvironment(appearance: appearance) {
            List {
                Section(L10n.Appearance.title) {
                    AppearancePicker(appearance: appearance)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.tramonto.palette.background)
        }
    }
}

#Preview("Gallery — Tramonto") {
    AppearancePickerTramontoPreview()
}
