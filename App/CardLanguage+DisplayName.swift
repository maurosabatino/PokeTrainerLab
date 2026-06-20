import Foundation
import PokeTrainerLabDomain

/// UI-facing display names for known card languages. Lives in the app target
/// because translation labels are a presentation concern, not domain.
extension CardLanguage {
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
