import Foundation

/// Studio pulito shape tokens: soft, round forms everywhere.
/// Cards 24-28 pt, cards in grids 16-20 pt, badges/chips/buttons full
/// capsule, floating tab bar ~32 pt with 16 pt margin.
enum PTLCornerRadius {
    static let sm: CGFloat = 10
    static let md: CGFloat = 14
    /// Icon tiles and inner elements.
    static let tile: CGFloat = 16
    static let lg: CGFloat = 18
    /// Trading cards inside grids (16-20 pt range).
    static let gridCard: CGFloat = 18
    /// Content cards (24-28 pt range, per theme via `AppTheme.cornerRadius`).
    static let card: CGFloat = 26
    static let cardLarge: CGFloat = 28
    static let xl: CGFloat = 26
    /// Floating tab bar.
    static let tabBar: CGFloat = 32
    /// Horizontal margin of the floating tab bar.
    static let tabBarMargin: CGFloat = 16
    static let pill: CGFloat = 999
}
