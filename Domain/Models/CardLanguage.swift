import Foundation

struct CardLanguage: Codable, Hashable {
    let identifier: String

    static let unknown = CardLanguage(identifier: "unknown")
    static let appDefault = CardLanguage(identifier: "it-IT")

    var displayName: String {
        switch identifier {
        case "it-IT": "Italiano"
        case "en-US": "English"
        case "de-DE": "Deutsch"
        case "fr-FR": "Français"
        case "es-ES": "Español"
        case "pt-BR": "Português (BR)"
        default: identifier
        }
    }
}
