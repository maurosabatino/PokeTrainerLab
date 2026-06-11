import Foundation

enum TrainerSubtype: String, Hashable {
    case item
    case supporter
    case stadium
    case tool
    case technicalMachine
    case unknown

    init(rawValue: String?) {
        switch rawValue?.normalizedForSearch {
        case "item":
            self = .item
        case "supporter":
            self = .supporter
        case "stadium":
            self = .stadium
        case "pokemon tool", "tool":
            self = .tool
        case "technical machine", "tm":
            self = .technicalMachine
        default:
            self = .unknown
        }
    }
}
