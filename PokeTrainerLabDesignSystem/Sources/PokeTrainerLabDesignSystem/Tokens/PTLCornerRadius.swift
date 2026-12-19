import Foundation

/// Studio pulito shape tokens: soft, round forms everywhere.
/// Cards 24-28 pt, cards in grids 16-20 pt, badges/chips/buttons full
/// capsule, floating tab bar ~32 pt with 16 pt margin.
public enum PTLCornerRadius {
    public static let sm: CGFloat = 10
    public static let md: CGFloat = 14
    /// Icon tiles and inner elements.
    public static let tile: CGFloat = 16
    public static let lg: CGFloat = 18
    /// Trading cards inside grids (16-20 pt range).
    public static let gridCard: CGFloat = 18
    /// Content cards (24-28 pt range, per theme via `AppTheme.cornerRadius`).
    public static let card: CGFloat = 26
    public static let cardLarge: CGFloat = 28
    public static let xl: CGFloat = 26
    /// Floating tab bar.
    public static let tabBar: CGFloat = 32
    /// Horizontal margin of the floating tab bar.
    public static let tabBarMargin: CGFloat = 16
    public static let pill: CGFloat = 999
}
