import Foundation

/// High-level card classification used by deck composition rules and filters.
public enum CardType: String, Sendable, Hashable, Codable, CaseIterable {
    case pokemon
    case trainer
    case energy
    case unknown

    public init(rawValue: String?) {
        switch rawValue {
        case "POKEMON": self = .pokemon
        case "TRAINER": self = .trainer
        case "ENERGY": self = .energy
        default: self = .unknown
        }
    }

    public var sortPriority: Int {
        switch self {
        case .pokemon: 0
        case .trainer: 1
        case .energy: 2
        case .unknown: 3
        }
    }
}
