import Foundation

/// UI-level preferences for the expansion screen. Lives in the app target
/// because both stored fields are SwiftUI display modes, not domain concepts.
struct ExpansionViewPreferences: Codable, Equatable {
    let displayMode: CollectionDisplayMode
    let sortMode: ExpansionSortMode

    static let `default` = ExpansionViewPreferences(
        displayMode: .regular,
        sortMode: .collectorNumber
    )
}
