import SwiftUI

/// Sober cold gradients derived from the active theme palette: hero and
/// accent surfaces get depth without new raw colors or warm tints.
/// Text never sits on the gradient stops directly except hero text,
/// whose AA pairs are verified against `hero` in token tests.
public enum PTLGradient {
    public static func hero(for theme: AppTheme) -> LinearGradient {
        LinearGradient(
            colors: [theme.palette.hero, theme.palette.hero.opacity(0.86)],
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
