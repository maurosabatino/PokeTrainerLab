import Foundation

enum ExpansionSortMode: String, CaseIterable, Codable, Hashable, Sendable {
    case collectorNumber
    case name
    case cardType

    var title: String {
        switch self {
        case .collectorNumber:
            "Numero"

        case .name:
            "Nome"

        case .cardType:
            "Tipo"
        }
    }
}
