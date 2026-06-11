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

    static let appBackground = Color(.systemBackground)
    static let groupedBackground = Color(.systemGroupedBackground)
    static let cardBackground = Color(.secondarySystemGroupedBackground)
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
    static let variantBadgeText = Color(.label)

    static let binderGradientStart = binderBlue.opacity(0.18)
    static let binderGradientEnd = holoCyan.opacity(0.10)

    static let iconTileBackground = binderBlue.opacity(0.16)
    static let iconTileForeground = binderBlue

    static let cardBorder = Color(.separator)

    static let missingSlotBackground = Color(.secondarySystemFill)
    static let success = Color.green
    static let warning = amber

    static let cardThumbnailBackground = Color(.secondarySystemBackground)
    static let cardThumbnailBorder = Color(.separator)
    static let cardThumbnailShadow = Color(.label).opacity(0.08)

    static let cardSlotPlaceholderBackground = binderBlue.opacity(0.08)
    static let cardSlotPlaceholderText = binderBlue.opacity(0.42)

    static let selectionOverlay = binderBlue.opacity(0.16)
    static let selectionBorder = binderBlue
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
