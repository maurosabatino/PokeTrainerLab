import SwiftUI
import UIKit

enum PTLColors {
    static let binderBlue = Color(
        red: 0.05,
        green: 0.48,
        blue: 0.95
    )

    static let holoCyan = Color(
        red: 0.10,
        green: 0.78,
        blue: 0.92
    )

    static let deepInk = Color(
        light: Color(
            red: 0.08,
            green: 0.10,
            blue: 0.16
        ),
        dark: Color(.label)
    )

    static let softInk = Color(
        light: Color(
            red: 0.42,
            green: 0.45,
            blue: 0.52
        ),
        dark: Color(.secondaryLabel)
    )

    static let binderSurface = Color(
        light: Color(
            red: 0.96,
            green: 0.97,
            blue: 0.99
        ),
        dark: Color(.systemGroupedBackground)
    )

    static let elevatedSurface = Color(
        light: Color(
            red: 0.91,
            green: 0.94,
            blue: 0.98
        ),
        dark: Color(.secondarySystemBackground)
    )

    static let amber = Color(
        red: 1.00,
        green: 0.70,
        blue: 0.18
    )

    static let appBackground = Color(
        light: Color(red: 0.97, green: 0.98, blue: 0.98), // Minimalist light gray background
        dark: Color(.systemBackground)
    )
    static let groupedBackground = Color(.systemGroupedBackground)
    static let cardBackground = Color(
        light: Color.white, // Pure white cards for the minimal look
        dark: Color(.secondarySystemGroupedBackground)
    )
    static let elevatedCardBackground = Color(.tertiarySystemBackground)

    static let primaryText = Color.primary
    static let secondaryText = Color.secondary

    static var accent: Color {
        palette(for: .studio).accent
    }

    static var selectedChipBackground: Color {
        palette(for: .studio).accent.opacity(0.18)
    }

    static let unselectedChipBackground = Color(.secondarySystemFill)

    static var selectedSegmentBackground: Color {
        palette(for: .studio).accent
    }

    static let selectedSegmentText = Color.white
    static let unselectedSegmentText = Color.secondary

    static var variantBadgeBackground: Color {
        palette(for: .studio).accent.opacity(0.18)
    }

    static let variantBadgeText = Color(.label)

    static var binderGradientStart: Color {
        palette(for: .studio).hero
    }

    static var binderGradientEnd: Color {
        palette(for: .studio).tint
    }

    static var iconTileBackground: Color {
        palette(for: .studio).tint
    }

    static var iconTileForeground: Color {
        palette(for: .studio).accent
    }

    static let cardBorder = Color(
        light: Color(red: 0.90, green: 0.91, blue: 0.92), // Ultra-thin light gray border
        dark: Color(.separator)
    )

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

    static let progressTrack = Color(
        light: Color(red: 0.93, green: 0.94, blue: 0.95),
        dark: Color(.systemGray6)
    )
    static let missingSlotBackground = Color(.secondarySystemFill)
    static let success = Color.green
    static let validationError = Color.red
    static let warning = amber

    static let cardThumbnailBackground = Color(.secondarySystemBackground)
    static let cardThumbnailBorder = Color(.separator)
    static let cardThumbnailShadow = Color(.label).opacity(0.04) // Very subtle shadow

    static var cardSlotPlaceholderBackground: Color {
        palette(for: .studio).accent.opacity(0.08)
    }

    static var cardSlotPlaceholderText: Color {
        palette(for: .studio).accent.opacity(0.42)
    }

    static var selectionOverlay: Color {
        palette(for: .studio).accent.opacity(0.15)
    }

    static var selectionBorder: Color {
        palette(for: .studio).accent
    }
}

extension Color {
    init(light: Color, dark: Color) {
        self.init(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(dark)
                : UIColor(light)
        })
    }
}

extension PTLColors {
    struct ThemePalette {
        let background: Color
        let surface: Color
        let accent: Color
        let tint: Color
        let hero: Color
        let heroText: Color
        let heroSecondary: Color
    }

    static func accent(for theme: AppTheme) -> Color {
        palette(for: theme).accent
    }

    static func palette(for theme: AppTheme) -> ThemePalette {
        switch theme {
        case .studio:
            ThemePalette(
                background: Color(light: Color(red: 0.97, green: 0.97, blue: 0.95), dark: Color(red: 0.09, green: 0.12, blue: 0.11)),
                surface: Color(.secondarySystemGroupedBackground),
                accent: Color(light: Color(red: 0.24, green: 0.39, blue: 0.31), dark: Color(red: 0.65, green: 0.81, blue: 0.70)),
                tint: Color(light: Color(red: 0.89, green: 0.93, blue: 0.88), dark: Color(red: 0.17, green: 0.24, blue: 0.19)),
                hero: Color(light: Color(red: 0.86, green: 0.90, blue: 0.82), dark: Color(red: 0.21, green: 0.29, blue: 0.22)),
                heroText: primaryText, heroSecondary: secondaryText
            )
        case .album:
            ThemePalette(
                background: Color(light: Color(red: 0.95, green: 0.95, blue: 0.98), dark: Color(red: 0.08, green: 0.09, blue: 0.15)),
                surface: Color(.secondarySystemGroupedBackground),
                accent: Color(light: Color(red: 0.32, green: 0.30, blue: 0.65), dark: Color(red: 0.74, green: 0.72, blue: 0.99)),
                tint: Color(light: Color(red: 0.90, green: 0.89, blue: 0.97), dark: Color(red: 0.22, green: 0.20, blue: 0.34)),
                hero: Color(red: 0.24, green: 0.24, blue: 0.46),
                heroText: Color(.white), heroSecondary: Color(.white).opacity(0.78)
            )
        case .arena:
            ThemePalette(
                background: Color(light: Color(red: 0.93, green: 0.95, blue: 0.96), dark: Color(red: 0.06, green: 0.10, blue: 0.13)),
                surface: Color(.secondarySystemGroupedBackground),
                accent: Color(light: Color(red: 0.08, green: 0.40, blue: 0.34), dark: Color(red: 0.49, green: 0.85, blue: 0.72)),
                tint: Color(light: Color(red: 0.87, green: 0.94, blue: 0.90), dark: Color(red: 0.13, green: 0.26, blue: 0.23)),
                hero: Color(red: 0.08, green: 0.23, blue: 0.22),
                heroText: Color(.white), heroSecondary: Color(.white).opacity(0.78)
            )
        }
    }
}
