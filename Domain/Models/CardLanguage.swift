import Foundation

struct CardLanguage: Hashable {
    let identifier: String

    static let unknown = CardLanguage(identifier: "unknown")
}
