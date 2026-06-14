import Foundation

struct CardLanguage: Codable, Hashable {
    let identifier: String

    static let unknown = CardLanguage(identifier: "unknown")
    static let appDefault = CardLanguage(identifier: "it-IT")

    var displayName: String {
        switch identifier {
        case "it-IT": return "Italiano"
        case "en-US": return "English"
        case "de-DE": return "Deutsch"
        case "fr-FR": return "Français"
        case "es-ES": return "Español"
        case "pt-BR": return "Português (BR)"
        default: return identifier
        }
    }
}
