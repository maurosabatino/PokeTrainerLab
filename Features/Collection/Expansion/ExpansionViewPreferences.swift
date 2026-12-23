import Foundation

/// UI-level preferences shared across expansion screens.
struct ExpansionViewPreferences: Codable, Equatable {
    let displayMode: CollectionDisplayMode
    let sortMode: ExpansionSortMode
    let ownershipFilter: ExpansionOwnershipFilter

    init(displayMode: CollectionDisplayMode, sortMode: ExpansionSortMode, ownershipFilter: ExpansionOwnershipFilter = .all) {
        self.displayMode = displayMode
        self.sortMode = sortMode
        self.ownershipFilter = ownershipFilter
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        displayMode = try values.decode(CollectionDisplayMode.self, forKey: .displayMode)
        sortMode = try values.decode(ExpansionSortMode.self, forKey: .sortMode)
        ownershipFilter = try values.decodeIfPresent(ExpansionOwnershipFilter.self, forKey: .ownershipFilter) ?? .all
    }

    static let `default` = ExpansionViewPreferences(displayMode: .regular, sortMode: .collectorNumber)
}
