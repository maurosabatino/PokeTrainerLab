import Foundation

struct TCGDexEndpointBuilder {
    func setURL(setCode: String, language: CardLanguage) -> URL {
        makeURL(path: "/v2/\(languageCode(for: language))/sets/\(setCode)")
    }

    // GET /v2/{lang}/sets/{setCode}/{localId}
    func cardURL(setCode: String, localId: String, language: CardLanguage) -> URL {
        makeURL(path: "/v2/\(languageCode(for: language))/sets/\(setCode)/\(localId)")
    }

    // GET /v2/en/series
    func seriesListURL() -> URL {
        makeURL(path: "/v2/en/series")
    }

    // GET /v2/en/sets — full ordered list (oldest first) for sort-order derivation.
    func setsListURL() -> URL {
        makeURL(path: "/v2/en/sets")
    }

    // GET /v2/{lang}/series/{id}
    func seriesDetailURL(id: String, languagePath: String = "en") -> URL {
        makeURL(path: "/v2/\(languagePath)/series/\(id)")
    }

    private func makeURL(path: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.tcgdex.net"
        components.path = path
        return components.url ?? URL(fileURLWithPath: "/")
    }

    private func languageCode(for language: CardLanguage) -> String {
        switch language.identifier {
        case "it-IT": return "it"
        case "de-DE": return "de"
        case "fr-FR": return "fr"
        case "es-ES": return "es"
        case "pt-BR": return "pt-br"
        default:      return "en"
        }
    }
}
