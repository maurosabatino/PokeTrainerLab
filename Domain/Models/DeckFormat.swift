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

    /// Regulation marks legal in Standard (H-series onward; E/F/G rotated out)
    static let standardLegalMarks: Set<String> = ["H", "I", "J"]
}
