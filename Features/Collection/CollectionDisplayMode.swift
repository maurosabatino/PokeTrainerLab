import Foundation

enum CollectionDisplayMode: String, CaseIterable, Codable, Hashable, Sendable {
    case regular
    case master

    var title: String {
        switch self {
        case .regular:
            "Regular"
        case .master:
            "Master"
        }
    }
}
