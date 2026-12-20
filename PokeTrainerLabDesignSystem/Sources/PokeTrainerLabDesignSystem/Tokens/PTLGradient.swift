import SwiftUI

/// Gradients derived from the active theme palette: hero and accent
/// surfaces get depth without new raw colors. Text sits on the hero
/// gradient, whose AA pairs are verified against both `hero` and
/// `heroEnd` in token tests; `accentSecondary` is decorative only.
public enum PTLGradient {
    public static func hero(for theme: AppTheme) -> LinearGradient {
        LinearGradient(
            colors: [theme.palette.hero, theme.palette.heroEnd],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// Accent -> decorative second accent, for preview swatches and
    /// non-text fills (never behind text).
    public static func accent(for theme: AppTheme) -> LinearGradient {
        LinearGradient(
            colors: [theme.palette.accent, theme.palette.accentSecondary],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static func surface(for theme: AppTheme) -> LinearGradient {
        LinearGradient(
            colors: [theme.palette.surface, theme.palette.surfaceMuted.opacity(0.55)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    public static func accentSoft(for theme: AppTheme) -> LinearGradient {
        LinearGradient(
            colors: [theme.palette.accentSoft, theme.palette.surface],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
