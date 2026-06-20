import Foundation

public enum TrainerSubtype: String, Sendable, Hashable, Codable, CaseIterable {
    case item
    case supporter
    case stadium
    case tool
    case technicalMachine
    case unknown

    public init(rawValue: String?) {
        switch rawValue?.normalizedForSearch {
        case "item": self = .item
        case "supporter": self = .supporter
        case "stadium": self = .stadium
        case "pokemon tool", "tool": self = .tool
        case "technical machine", "tm": self = .technicalMachine
        default: self = .unknown
        }
    }
}

public struct TrainerDetails: Sendable, Hashable, Codable {
    public let subtype: TrainerSubtype
    public let rawSubtype: String?

    public init(subtype: TrainerSubtype, rawSubtype: String? = nil) {
        self.subtype = subtype
        self.rawSubtype = rawSubtype
    }
}
