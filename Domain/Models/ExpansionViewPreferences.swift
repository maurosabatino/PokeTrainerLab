import Foundation

struct ExpansionViewPreferences: Codable, Equatable {
    let displayMode: CollectionDisplayMode
    let sortMode: ExpansionSortMode

    static let `default` = ExpansionViewPreferences(
        displayMode: .regular,
        sortMode: .collectorNumber
    )
}
