import SwiftUI
import UIKit

/// "Studio pulito" design tokens (approved direction, 2026-12-15).
///
/// Cold clean neutrals, indigo accent, mint for OK states. This file is the
/// only place raw color values may live: feature code uses `PTLColors.*`
/// semantic tokens or the active theme palette (`appTheme.palette.*`).
///
/// Text-bearing pairs are chosen for WCAG AA contrast (>= 4.5:1) in light
/// and dark for every theme; `PTLDesignTokenTests` verifies the hex specs.
/// Where a brand fill is too light for small text on its soft background
/// (accent on accentSoft, success on successSoft), a darker `*Text` variant
/// carries the text and the base token stays a fill/icon color.
enum PTLColors {
    // MARK: - Studio pulito core tokens (default theme)

    static var background: Color { palette(for: .studio).background }
    static var surface: Color { palette(for: .studio).surface }
    static var surfaceMuted: Color { palette(for: .studio).surfaceMuted }
    static var textPrimary: Color { palette(for: .studio).textPrimary }
    static var textSecondary: Color { palette(for: .studio).textSecondary }
    static var accent: Color { palette(for: .studio).accent }
    static var accentText: Color { palette(for: .studio).accentText }
    static var accentSoft: Color { palette(for: .studio).accentSoft }
    static var onAccent: Color { palette(for: .studio).onAccent }
    static var success: Color { palette(for: .studio).success }
    static var successText: Color { palette(for: .studio).successText }
    static var successSoft: Color { palette(for: .studio).successSoft }
    static var warning: Color { palette(for: .studio).warning }
    static var warningSoft: Color { palette(for: .studio).warningSoft }
    static var danger: Color { palette(for: .studio).danger }
    static var dangerSoft: Color { palette(for: .studio).dangerSoft }
    static var border: Color { palette(for: .studio).border }

    /// Cold ink used for soft shadows (`#17233B` at low opacity, see PTLShadow).
    static let shadowInk = Color(hex: 0x17233B)

    // MARK: - Legacy semantic aliases (kept for existing call sites)

    static var binderBlue: Color { accent }
    static let holoCyan = Color(red: 0.10, green: 0.78, blue: 0.92)

    /// Decorative iridescence for foil artwork overlays (never text).
    static let holoIridescence: [Color] = [
        Color(hue: 0.58, saturation: 0.50, brightness: 0.95),
        Color(hue: 0.72, saturation: 0.45, brightness: 0.90),
        Color(hue: 0.88, saturation: 0.40, brightness: 0.95),
        Color(hue: 0.08, saturation: 0.50, brightness: 0.90),
        Color(hue: 0.42, saturation: 0.45, brightness: 0.92),
        Color(hue: 0.58, saturation: 0.50, brightness: 0.95)
    ]
    static var deepInk: Color { textPrimary }
    static var softInk: Color { textSecondary }
    static var binderSurface: Color { background }
    static var elevatedSurface: Color { surfaceMuted }

    /// Amber fill for large icons/indicators only; use `warning` for text.
    static let amber = Color(red: 1.00, green: 0.70, blue: 0.18)

    static var appBackground: Color { background }
    static var groupedBackground: Color { background }
    static var cardBackground: Color { surface }
    static var elevatedCardBackground: Color { surfaceMuted }

    static var primaryText: Color { textPrimary }
    static var secondaryText: Color { textSecondary }

    static var selectedChipBackground: Color { accentSoft }
    static var unselectedChipBackground: Color { surfaceMuted }
    static var selectedSegmentBackground: Color { accent }
    static var selectedSegmentText: Color { onAccent }
    static var unselectedSegmentText: Color { textSecondary }

    static var variantBadgeBackground: Color { accentSoft }
    static var variantBadgeText: Color { accentText }

    static var binderGradientStart: Color { palette(for: .studio).hero }
    static var binderGradientEnd: Color { accentSoft }
    static var iconTileBackground: Color { accentSoft }
    static var iconTileForeground: Color { accentText }
    static var cardBorder: Color { border }

    /// Text/icon color on top of card artwork and photo overlays.
    static let overlayText = Color.white
    static let overlayScrim = Color.black.opacity(0.75)
    static let overlayShadow = Color.black.opacity(0.4)
    static let fullscreenBackground = Color.black
    static let badgeStroke = Color.white.opacity(0.55)
    static let energyLabelDark = Color.black.opacity(0.65)

    // Energy type colors (card-game semantics, theme-independent).
    static let energyGrass = Color(red: 0.22, green: 0.76, blue: 0.32)
    static let energyFire = Color(red: 0.91, green: 0.25, blue: 0.11)
    static let energyWater = Color(red: 0.23, green: 0.56, blue: 0.91)
    static let energyLightning = Color(red: 0.98, green: 0.80, blue: 0.00)
    static let energyPsychic = Color(red: 0.62, green: 0.32, blue: 0.88)
    static let energyFighting = Color(red: 0.60, green: 0.32, blue: 0.12)
    static let energyDarkness = Color(red: 0.18, green: 0.18, blue: 0.22)
    static let energyMetal = Color(red: 0.57, green: 0.63, blue: 0.72)
    static let energyColorless = Color(red: 0.84, green: 0.80, blue: 0.74)
    static let energyDragon = Color(red: 0.36, green: 0.28, blue: 0.82)

    static var progressTrack: Color { surfaceMuted }
    static var missingSlotBackground: Color { surfaceMuted }
    static var validationError: Color { danger }

    static var cardThumbnailBackground: Color { surfaceMuted }
    static var cardThumbnailBorder: Color { border }
    static var cardThumbnailShadow: Color { shadowInk.opacity(0.08) }

    static var cardSlotPlaceholderBackground: Color { accentSoft }
    static var cardSlotPlaceholderText: Color { accentText }
    static var selectionOverlay: Color { accentSoft }
    static var selectionBorder: Color { accent }
}

extension Color {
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

extension PTLColors {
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
        let heroText: ColorSpec
        let heroSecondary: ColorSpec
    }

    /// Resolved colors for one theme mode, derived from its `PaletteSpec`.
    struct ThemePalette {
        let spec: PaletteSpec

        var background: Color { spec.background.color }
        var surface: Color { spec.surface.color }
        var surfaceMuted: Color { spec.surfaceMuted.color }
        var textPrimary: Color { spec.textPrimary.color }
        var textSecondary: Color { spec.textSecondary.color }
        var accent: Color { spec.accent.color }
        var accentText: Color { spec.accentText.color }
        var accentSoft: Color { spec.accentSoft.color }
        var onAccent: Color { spec.onAccent.color }
        var success: Color { spec.success.color }
        var successText: Color { spec.successText.color }
        var successSoft: Color { spec.successSoft.color }
        var warning: Color { spec.warning.color }
        var warningSoft: Color { spec.warningSoft.color }
        var danger: Color { spec.danger.color }
        var dangerSoft: Color { spec.dangerSoft.color }
        var border: Color { spec.border.color }
        var hero: Color { spec.hero.color }
        var heroText: Color { spec.heroText.color }
        var heroSecondary: Color { spec.heroSecondary.color }

        /// Legacy alias: soft accent fill for chips, tiles and badges.
        var tint: Color { accentSoft }
    }

    static func accent(for theme: AppTheme) -> Color {
        palette(for: theme).accent
    }

    static func palette(for theme: AppTheme) -> ThemePalette {
        ThemePalette(spec: spec(for: theme))
    }

    static func spec(for theme: AppTheme) -> PaletteSpec {
        switch theme {
        case .studio: studioSpec
        case .album: albumSpec
        case .arena: arenaSpec
        }
    }

    /// Studio pulito (default): `#F4F6F9` background, white surface,
    /// `#E9EDF3` muted, `#17233B`/`#55657D` text, indigo `#486AB8`
    /// (darkened from `#4C6FBF`/`#5B6B82` in the 2026-12-17 accessibility
    /// audit: accent on background was 4.48:1, textSecondary on
    /// accentSoft 4.32:1, both below WCAG AA 4.5:1 for small text),
    /// accentSoft `#DCE6F7`, success `#1E7A5A` on mint `#C9F0DC`.
    private static let studioSpec = PaletteSpec(
        background: ColorSpec(light: 0xF4F6F9, dark: 0x0E1626),
        surface: ColorSpec(light: 0xFFFFFF, dark: 0x18253D),
        surfaceMuted: ColorSpec(light: 0xE9EDF3, dark: 0x22314F),
        textPrimary: ColorSpec(light: 0x17233B, dark: 0xEEF3FA),
        textSecondary: ColorSpec(light: 0x55657D, dark: 0xAFC0D8),
        accent: ColorSpec(light: 0x486AB8, dark: 0x93B4EE),
        accentText: ColorSpec(light: 0x3D5FA6, dark: 0xA9C4F5),
        accentSoft: ColorSpec(light: 0xDCE6F7, dark: 0x243A63),
        onAccent: ColorSpec(light: 0xFFFFFF, dark: 0x0E1626),
        success: ColorSpec(light: 0x1E7A5A, dark: 0x7FE3BC),
        successText: ColorSpec(light: 0x17684D, dark: 0x7FE3BC),
        successSoft: ColorSpec(light: 0xC9F0DC, dark: 0x173D31),
        warning: ColorSpec(light: 0x8A5A00, dark: 0xF2C14E),
        warningSoft: ColorSpec(light: 0xFBEBC8, dark: 0x3D2F10),
        danger: ColorSpec(light: 0xB42318, dark: 0xFF9D8F),
        dangerSoft: ColorSpec(light: 0xFDE3E0, dark: 0x451F1C),
        border: ColorSpec(light: 0xD8DFEA, dark: 0x2E4062),
        hero: ColorSpec(light: 0xDCE6F7, dark: 0x1D3159),
        heroText: ColorSpec(light: 0x17233B, dark: 0xEEF3FA),
        heroSecondary: ColorSpec(light: 0x46586F, dark: 0xC3D2E8)
    )

    /// Album: softer micro-variation for the collection. Still cold
    /// blue-grey neutrals — explicitly no cream/peach palette.
    private static let albumSpec = PaletteSpec(
        background: ColorSpec(light: 0xF1F4FA, dark: 0x101A2E),
        surface: ColorSpec(light: 0xFFFFFF, dark: 0x1A2947),
        surfaceMuted: ColorSpec(light: 0xE3EAF5, dark: 0x27395E),
        textPrimary: ColorSpec(light: 0x1B2A44, dark: 0xEEF3FA),
        textSecondary: ColorSpec(light: 0x4F6179, dark: 0xB4C3DA),
        accent: ColorSpec(light: 0x4668B8, dark: 0x9AB8F2),
        accentText: ColorSpec(light: 0x37599E, dark: 0xB0C8F7),
        accentSoft: ColorSpec(light: 0xD8E3F6, dark: 0x2A4068),
        onAccent: ColorSpec(light: 0xFFFFFF, dark: 0x101A2E),
        success: ColorSpec(light: 0x1E7A5A, dark: 0x7FE3BC),
        successText: ColorSpec(light: 0x17684D, dark: 0x7FE3BC),
        successSoft: ColorSpec(light: 0xC9F0DC, dark: 0x173D31),
        warning: ColorSpec(light: 0x8A5A00, dark: 0xF2C14E),
        warningSoft: ColorSpec(light: 0xFBEBC8, dark: 0x3D2F10),
        danger: ColorSpec(light: 0xB42318, dark: 0xFF9D8F),
        dangerSoft: ColorSpec(light: 0xFDE3E0, dark: 0x451F1C),
        border: ColorSpec(light: 0xD3DDF0, dark: 0x33497A),
        hero: ColorSpec(light: 0xE2EBFA, dark: 0x22365E),
        heroText: ColorSpec(light: 0x1B2A44, dark: 0xEEF3FA),
        heroSecondary: ColorSpec(light: 0x425672, dark: 0xC9D7EC)
    )

    /// Arena: high-contrast tournament mode. Dark is only the system dark
    /// variant of the same structure, never a separate layout.
    private static let arenaSpec = PaletteSpec(
        background: ColorSpec(light: 0xEDF1F7, dark: 0x070D1A),
        surface: ColorSpec(light: 0xFFFFFF, dark: 0x101C31),
        surfaceMuted: ColorSpec(light: 0xDDE5F0, dark: 0x1B2B47),
        textPrimary: ColorSpec(light: 0x0D1830, dark: 0xF7FAFF),
        textSecondary: ColorSpec(light: 0x3F5170, dark: 0xC2D0E4),
        accent: ColorSpec(light: 0x2F56A6, dark: 0x9DBDFF),
        accentText: ColorSpec(light: 0x274A8F, dark: 0xB7CFFF),
        accentSoft: ColorSpec(light: 0xCBD9F2, dark: 0x22365E),
        onAccent: ColorSpec(light: 0xFFFFFF, dark: 0x0A1526),
        success: ColorSpec(light: 0x14634A, dark: 0x8FF0C6),
        successText: ColorSpec(light: 0x0F563F, dark: 0x8FF0C6),
        successSoft: ColorSpec(light: 0xBCE8D2, dark: 0x123A2C),
        warning: ColorSpec(light: 0x7A4D00, dark: 0xFFCE54),
        warningSoft: ColorSpec(light: 0xF7E3B8, dark: 0x3A2C08),
        danger: ColorSpec(light: 0xA61C12, dark: 0xFFAB9E),
        dangerSoft: ColorSpec(light: 0xFADBD7, dark: 0x471E19),
        border: ColorSpec(light: 0xC3CFE2, dark: 0x2A3F63),
        hero: ColorSpec(light: 0x12264D, dark: 0x12264D),
        heroText: ColorSpec(light: 0xFFFFFF, dark: 0xFFFFFF),
        heroSecondary: ColorSpec(light: 0xD6E2F5, dark: 0xD6E2F5)
    )
}
