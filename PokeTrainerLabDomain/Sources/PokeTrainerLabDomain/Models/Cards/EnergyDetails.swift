import Foundation

public enum EnergyCardKind: Sendable, Hashable, Codable {
    case basic
    case special
    case unknown
}

public struct EnergyDetails: Sendable, Hashable, Codable {
    public let kind: EnergyCardKind

    public init(kind: EnergyCardKind) {
        self.kind = kind
    }
}
