import SwiftUI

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
        red: 0.08,
        green: 0.10,
        blue: 0.16
    )

    static let softInk = Color(
        red: 0.42,
        green: 0.45,
        blue: 0.52
    )

    static let binderSurface = Color(
        red: 0.96,
        green: 0.97,
        blue: 0.99
    )

    static let elevatedSurface = Color(
        red: 0.91,
        green: 0.94,
        blue: 0.98
    )

    static let amber = Color(
        red: 1.00,
        green: 0.70,
        blue: 0.18
    )

    static let appBackground = Color(.systemBackground)
    static let groupedBackground = binderSurface
    static let cardBackground = elevatedSurface
    static let elevatedCardBackground = Color(.tertiarySystemBackground)

    static let primaryText = Color.primary
    static let secondaryText = Color.secondary

    static let accent = binderBlue

    static let selectedChipBackground = binderBlue.opacity(0.18)
    static let unselectedChipBackground = Color(.secondarySystemFill)

    static let selectedSegmentBackground = binderBlue
    static let selectedSegmentText = Color.white
    static let unselectedSegmentText = Color.secondary

    static let variantBadgeBackground = holoCyan.opacity(0.28)
    static let variantBadgeText = deepInk

    static let binderGradientStart = binderBlue.opacity(0.18)
    static let binderGradientEnd = holoCyan.opacity(0.10)

    static let iconTileBackground = binderBlue.opacity(0.16)
    static let iconTileForeground = binderBlue

    static let cardBorder = Color.white.opacity(0.55)

    static let missingSlotBackground = Color(.secondarySystemFill)
    static let success = Color.green
    static let warning = amber

    static let cardThumbnailBackground = Color.white.opacity(0.72)
    static let cardThumbnailBorder = Color.white.opacity(0.70)
    static let cardThumbnailShadow = Color.black.opacity(0.10)

    static let cardSlotPlaceholderBackground = binderBlue.opacity(0.08)
    static let cardSlotPlaceholderText = binderBlue.opacity(0.42)

    static let selectionOverlay = binderBlue.opacity(0.16)
    static let selectionBorder = binderBlue
}
