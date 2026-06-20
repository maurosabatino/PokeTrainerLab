import Foundation

/// Special rule marks attached to a card (Pokémon-ex, V/VMAX/VSTAR, Radiant,
/// ACE SPEC, etc.). Drives deck validation copy limits and format legality.
public enum CardRuleMark: Sendable, Hashable, Codable {
    case pokemonEx
    case megaPokemonEx
    case pokemonV
    case pokemonVMAX
    case pokemonVSTAR
    case pokemonGX
    case radiant
    case aceSpec
    case ancient
    case future
    case prismStar
    case unknown(String)
}

public struct CardRuleIdentity: Sendable, Hashable, Codable {
    public let marks: Set<CardRuleMark>

    public init(marks: Set<CardRuleMark> = []) {
        self.marks = marks
    }

    public var isSpecialRuleCard: Bool { !marks.isEmpty }

    public func contains(_ mark: CardRuleMark) -> Bool {
        marks.contains(mark)
    }
}
