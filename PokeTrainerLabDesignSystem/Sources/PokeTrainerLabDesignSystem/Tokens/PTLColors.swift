import SwiftUI
import UIKit

/// Design tokens. "Studio pulito" (approved direction, 2026-12-15) is
/// the default theme; the full catalog (Album, Arena, Vetro profondo,
/// Editoriale, Arcade, Notte holo, Foresta, Oceano, Tramonto) lives in
/// `ThemeRegistry.swift`, the only place raw color values may live.
///
/// Feature code uses the active theme palette (`appTheme.palette.*`) so
/// it follows the selected theme instantly. The static `PTLColors.*`
/// aliases below are pinned to Studio and exist only for legacy call
/// sites that have no theme in scope yet — new code must not use them
/// for theme-bearing colors.
///
/// Text-bearing pairs are chosen for WCAG AA contrast (>= 4.5:1) in light
/// and dark for every theme; `PTLDesignTokenTests` verifies the hex specs.
/// Where a brand fill is too light for small text on its soft background
/// (accent on accentSoft, success on successSoft), a darker `*Text` variant
/// carries the text and the base token stays a fill/icon color.
public enum PTLColors {
    // MARK: - Studio-pinned legacy aliases (prefer `appTheme.palette.*`)

    public static var background: Color { palette(for: .studio).background }
    public static var surface: Color { palette(for: .studio).surface }
    public static var surfaceMuted: Color { palette(for: .studio).surfaceMuted }
    public static var textPrimary: Color { palette(for: .studio).textPrimary }
    public static var textSecondary: Color { palette(for: .studio).textSecondary }
    public static var accent: Color { palette(for: .studio).accent }
    public static var accentText: Color { palette(for: .studio).accentText }
    public static var accentSoft: Color { palette(for: .studio).accentSoft }
    public static var onAccent: Color { palette(for: .studio).onAccent }
    public static var success: Color { palette(for: .studio).success }
    public static var successText: Color { palette(for: .studio).successText }
    public static var successSoft: Color { palette(for: .studio).successSoft }
    public static var warning: Color { palette(for: .studio).warning }
    public static var warningSoft: Color { palette(for: .studio).warningSoft }
    public static var danger: Color { palette(for: .studio).danger }
    public static var dangerSoft: Color { palette(for: .studio).dangerSoft }
    public static var border: Color { palette(for: .studio).border }

    /// Cold ink used for soft shadows (`#17233B` at low opacity, see PTLShadow).
    public static let shadowInk = Color(hex: 0x17233B)

    // MARK: - Legacy semantic aliases (kept for existing call sites)

    public static var binderBlue: Color { accent }
    public static let holoCyan = Color(red: 0.10, green: 0.78, blue: 0.92)

    /// Decorative iridescence for foil artwork overlays (never text).
    public static let holoIridescence: [Color] = [
        Color(hue: 0.58, saturation: 0.50, brightness: 0.95),
        Color(hue: 0.72, saturation: 0.45, brightness: 0.90),
        Color(hue: 0.88, saturation: 0.40, brightness: 0.95),
        Color(hue: 0.08, saturation: 0.50, brightness: 0.90),
        Color(hue: 0.42, saturation: 0.45, brightness: 0.92),
        Color(hue: 0.58, saturation: 0.50, brightness: 0.95)
    ]
    public static var deepInk: Color { textPrimary }
    public static var softInk: Color { textSecondary }
    public static var binderSurface: Color { background }
    public static var elevatedSurface: Color { surfaceMuted }

    /// Amber fill for large icons/indicators only; use `warning` for text.
    public static let amber = Color(red: 1.00, green: 0.70, blue: 0.18)

    public static var appBackground: Color { background }
    public static var groupedBackground: Color { background }
    public static var cardBackground: Color { surface }
    public static var elevatedCardBackground: Color { surfaceMuted }

    public static var primaryText: Color { textPrimary }
    public static var secondaryText: Color { textSecondary }

    public static var selectedChipBackground: Color { accentSoft }
    public static var unselectedChipBackground: Color { surfaceMuted }
    public static var selectedSegmentBackground: Color { accent }
    public static var selectedSegmentText: Color { onAccent }
    public static var unselectedSegmentText: Color { textSecondary }

    public static var variantBadgeBackground: Color { accentSoft }
    public static var variantBadgeText: Color { accentText }

    public static var binderGradientStart: Color { palette(for: .studio).hero }
    public static var binderGradientEnd: Color { accentSoft }
    public static var iconTileBackground: Color { accentSoft }
    public static var iconTileForeground: Color { accentText }
    public static var cardBorder: Color { border }

    /// Text/icon color on top of card artwork and photo overlays.
    public static let overlayText = Color.white
    public static let overlayScrim = Color.black.opacity(0.75)
    public static let overlayShadow = Color.black.opacity(0.4)
    public static let fullscreenBackground = Color.black
    public static let badgeStroke = Color.white.opacity(0.55)
    public static let energyLabelDark = Color.black.opacity(0.65)

    // Energy type colors (card-game semantics, theme-independent).
    public static let energyGrass = Color(red: 0.22, green: 0.76, blue: 0.32)
    public static let energyFire = Color(red: 0.91, green: 0.25, blue: 0.11)
    public static let energyWater = Color(red: 0.23, green: 0.56, blue: 0.91)
    public static let energyLightning = Color(red: 0.98, green: 0.80, blue: 0.00)
    public static let energyPsychic = Color(red: 0.62, green: 0.32, blue: 0.88)
    public static let energyFighting = Color(red: 0.60, green: 0.32, blue: 0.12)
    public static let energyDarkness = Color(red: 0.18, green: 0.18, blue: 0.22)
    public static let energyMetal = Color(red: 0.57, green: 0.63, blue: 0.72)
    public static let energyColorless = Color(red: 0.84, green: 0.80, blue: 0.74)
    public static let energyDragon = Color(red: 0.36, green: 0.28, blue: 0.82)
    public static let energyFairy = Color(red: 0.91, green: 0.35, blue: 0.67)

    public static var progressTrack: Color { surfaceMuted }
    public static var missingSlotBackground: Color { surfaceMuted }
    public static var validationError: Color { danger }

    public static var cardThumbnailBackground: Color { surfaceMuted }
    public static var cardThumbnailBorder: Color { border }
    public static var cardThumbnailShadow: Color { shadowInk.opacity(0.08) }

    public static var cardSlotPlaceholderBackground: Color { accentSoft }
    public static var cardSlotPlaceholderText: Color { accentText }
    public static var selectionOverlay: Color { accentSoft }
    public static var selectionBorder: Color { accent }
}

public extension Color {
    init(light: Color, dark: Color) {
        self.init(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(dark)
                : UIColor(light)
        })
    }

    /// sRGB hex literal, e.g. `Color(hex: 0xF4F6F9)`. Token file use only.
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

// MARK: - Theme palettes

public extension PTLColors {
    /// Light/dark hex pair for one token. Pure data so contrast is testable
    /// without resolving dynamic colors.
    struct ColorSpec: Equatable, Sendable {
        let light: UInt32
        let dark: UInt32

        var color: Color {
            Color(light: Color(hex: light), dark: Color(hex: dark))
        }
    }

    /// Hex specs for one theme mode. Structure is identical across themes;
    /// only these values (and corner radii) change.
    struct PaletteSpec: Equatable, Sendable {
        let background: ColorSpec
        let surface: ColorSpec
        let surfaceMuted: ColorSpec
        let textPrimary: ColorSpec
        let textSecondary: ColorSpec
        let accent: ColorSpec
        let accentText: ColorSpec
        let accentSoft: ColorSpec
        let onAccent: ColorSpec
        let success: ColorSpec
        let successText: ColorSpec
        let successSoft: ColorSpec
        let warning: ColorSpec
        let warningSoft: ColorSpec
        let danger: ColorSpec
        let dangerSoft: ColorSpec
        let border: ColorSpec
        let hero: ColorSpec
        /// Far stop of the hero gradient; AA-checked like `hero`.
        let heroEnd: ColorSpec
        let heroText: ColorSpec
        let heroSecondary: ColorSpec
        /// Decorative second accent (gradients, swatches); never text.
        let accentSecondary: ColorSpec
        /// Decorative shadow ink for this theme; never text.
        let shadowInk: ColorSpec
    }

    /// Resolved colors for one theme mode, derived from its `PaletteSpec`.
    struct ThemePalette {
        let spec: PaletteSpec

        public var background: Color { spec.background.color }
        public var surface: Color { spec.surface.color }
        public var surfaceMuted: Color { spec.surfaceMuted.color }
        public var textPrimary: Color { spec.textPrimary.color }
        public var textSecondary: Color { spec.textSecondary.color }
        public var accent: Color { spec.accent.color }
        public var accentText: Color { spec.accentText.color }
        public var accentSoft: Color { spec.accentSoft.color }
        public var onAccent: Color { spec.onAccent.color }
        public var success: Color { spec.success.color }
        public var successText: Color { spec.successText.color }
        public var successSoft: Color { spec.successSoft.color }
        public var warning: Color { spec.warning.color }
        public var warningSoft: Color { spec.warningSoft.color }
        public var danger: Color { spec.danger.color }
        public var dangerSoft: Color { spec.dangerSoft.color }
        public var border: Color { spec.border.color }
        public var hero: Color { spec.hero.color }
        public var heroEnd: Color { spec.heroEnd.color }
        public var heroText: Color { spec.heroText.color }
        public var heroSecondary: Color { spec.heroSecondary.color }
        public var accentSecondary: Color { spec.accentSecondary.color }
        public var shadowInk: Color { spec.shadowInk.color }

        /// Legacy alias: soft accent fill for chips, tiles and badges.
        public var tint: Color { accentSoft }
    }

    static func accent(for theme: AppTheme) -> Color {
        palette(for: theme).accent
    }

    static func palette(for theme: AppTheme) -> ThemePalette {
        ThemePalette(spec: spec(for: theme))
    }

    /// Complete light/dark tokens live in the declarative catalog
    /// (`ThemeRegistry.swift`); this is only the lookup.
    static func spec(for theme: AppTheme) -> PaletteSpec {
        theme.definition.spec
    }
}
