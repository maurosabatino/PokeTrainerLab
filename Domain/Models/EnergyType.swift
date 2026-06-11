import Foundation

enum EnergyType: String, Hashable {
    case grass
    case fire
    case water
    case lightning
    case psychic
    case fighting
    case darkness
    case metal
    case dragon
    case colorless
    case unknown

    init(rawValue: String?) {
        switch rawValue {
        case "GRASS":
            self = .grass
        case "FIRE":
            self = .fire
        case "WATER":
            self = .water
        case "LIGHTNING":
            self = .lightning
        case "PSYCHIC":
            self = .psychic
        case "FIGHTING":
            self = .fighting
        case "DARKNESS":
            self = .darkness
        case "METAL":
            self = .metal
        case "DRAGON":
            self = .dragon
        case "COLORLESS":
            self = .colorless
        default:
            self = .unknown
        }
    }
}
