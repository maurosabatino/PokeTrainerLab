import Foundation

public struct CardFoil: Sendable, Hashable, Codable {
    public let type: String
    public let mask: String?

    public init(type: String, mask: String? = nil) {
        self.type = type
        self.mask = mask
    }

    public var normalizedType: String { type.normalizedForSearch }
    public var normalizedMask: String? { mask?.normalizedForSearch }

    public var isReverse: Bool { normalizedMask == "reverse" }
    public var isEtched: Bool { normalizedMask == "etched" }
    public var isRainbow: Bool { normalizedType.contains("rainbow") }
    public var isAceFoil: Bool { normalizedType == "ace_foil" }

    public enum BallPattern: String, Sendable {
        case pokeBall, masterBall
    }

    /// Explicit standard-size parallel variant from the catalog. A plain
    /// reverse, an additional stamp, or an unknown variant is not evidence.
    public var ballPattern: BallPattern? {
        let tokens = type.normalizedForSearch.split(separator: "+", omittingEmptySubsequences: false)
        guard tokens.count == 2, tokens.first == "reverse", let descriptor = tokens.last else { return nil }
        switch descriptor {
        case "foil-pokeball", "foil-poke-ball", "subtype-pokeball", "subtype-poke-ball": return .pokeBall
        case "foil-masterball", "foil-master-ball", "subtype-masterball", "subtype-master-ball": return .masterBall
        default: return nil
        }
    }

    /// Stable sort priority used by collection slot rendering — regular first,
    /// then alternative finishes in a consistent order.
    public var sortPriority: Int {
        if isReverse { return 10 }
        if isEtched { return 20 }
        if isRainbow { return 30 }
        if isAceFoil { return 40 }
        return 50
    }
}
