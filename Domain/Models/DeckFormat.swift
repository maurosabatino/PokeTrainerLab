import Foundation

enum DeckFormat: String, CaseIterable, Codable, Hashable {
    case standard
    case expanded
    case unlimited

    var displayName: String {
        switch self {
        case .standard: "Standard"
        case .expanded: "Expanded"
        case .unlimited: "Unlimited"
        }
    }

    /// Regulation marks legal in Standard (E-series onward)
    static let standardLegalMarks: Set<String> = ["E", "F", "G", "H", "I"]
}
