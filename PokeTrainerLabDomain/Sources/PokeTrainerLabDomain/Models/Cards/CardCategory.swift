import Foundation

/// Richer-than-`CardType` category that carries stage/subtype context for
/// tag building and display logic.
public enum CardCategory: Sendable, Hashable, Codable {
    case pokemon(stage: String?)
    case trainer(subtype: String?)
    case energy
    case unknown
}
