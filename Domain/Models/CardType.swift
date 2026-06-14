import Foundation

enum CardType: String, Hashable {
    case pokemon
    case trainer
    case energy
    case unknown

    init(rawValue: String?) {
        switch rawValue {
        case "POKEMON":
            self = .pokemon
        case "TRAINER":
            self = .trainer
        case "ENERGY":
            self = .energy
        default:
            self = .unknown
        }
    }

    var sortPriority: Int {
        switch self {
        case .pokemon: 0
        case .trainer: 1
        case .energy: 2
        case .unknown: 3
        }
    }
}
