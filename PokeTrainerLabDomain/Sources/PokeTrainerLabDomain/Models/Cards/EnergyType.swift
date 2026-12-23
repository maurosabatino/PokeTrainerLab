import Foundation

public enum EnergyType: String, Sendable, Hashable, Codable, CaseIterable {
    case grass
    case fire
    case water
    case lightning
    case psychic
    case fighting
    case darkness
    case metal
    case dragon
    /// Historical Pokémon TCG Fairy type (XY and Sun & Moon catalogues).
    case fairy
    case colorless
    case unknown

    public init(rawValue: String?) {
        switch rawValue?.uppercased() {
        case "GRASS": self = .grass
        case "FIRE": self = .fire
        case "WATER": self = .water
        case "LIGHTNING": self = .lightning
        case "PSYCHIC": self = .psychic
        case "FIGHTING": self = .fighting
        case "DARKNESS": self = .darkness
        case "METAL": self = .metal
        case "DRAGON": self = .dragon
        case "FAIRY": self = .fairy
        case "COLORLESS": self = .colorless
        default: self = .unknown
        }
    }
}
