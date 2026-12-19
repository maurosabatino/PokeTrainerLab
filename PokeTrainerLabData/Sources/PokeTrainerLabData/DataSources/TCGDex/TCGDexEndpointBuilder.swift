import Foundation
import PokeTrainerLabDomain

/// Builds TCGDex REST URLs. All URLs are language-scoped — the v2 API uses
/// `/v2/{lang}/...` path segments and returns localised content there.
struct TCGDexEndpointBuilder: Sendable {
    static let defaultBaseURL = URL(string: "https://api.tcgdex.net/v2") ?? URL(fileURLWithPath: "/")

    let baseURL: URL

    init(baseURL: URL = TCGDexEndpointBuilder.defaultBaseURL) {
        self.baseURL = baseURL
    }

    /// Maps a Domain language identifier into TCGDex's URL path segment.
    /// Returns `nil` for languages we don't support — caller decides whether
    /// to throw or skip silently.
    func pathSegment(for language: CardLanguage) -> String? {
        switch language.identifier.lowercased() {
        case "en-us", "en-gb", "en": return "en"
        case "it-it", "it": return "it"
        case "de-de", "de": return "de"
        case "fr-fr", "fr": return "fr"
        case "es-es", "es": return "es"
        case "pt-br", "pt-pt", "pt": return "pt-br"
        // Japanese is a separate catalog (own series/sets/numbering),
        // not a localization of the international one.
        case "ja-jp", "ja": return "ja"
        case "ko-kr", "ko": return "ko"
        case "zh-tw": return "zh-tw"
        default: return nil
        }
    }

    func seriesListURL(language: CardLanguage) -> URL? {
        guard let segment = pathSegment(for: language) else { return nil }
        return filteredListURL(languageSegment: segment, path: "series")
    }

    func seriesDetailURL(language: CardLanguage, seriesID: String) -> URL? {
        guard let segment = pathSegment(for: language) else { return nil }
        return baseURL.appendingPathComponent(segment).appendingPathComponent("series").appendingPathComponent(seriesID)
    }

    func setsListURL(language: CardLanguage) -> URL? {
        guard let segment = pathSegment(for: language) else { return nil }
        return baseURL.appendingPathComponent(segment).appendingPathComponent("sets")
    }

    func setDetailURL(language: CardLanguage, setCode: String) -> URL? {
        guard let segment = pathSegment(for: language) else { return nil }
        return baseURL.appendingPathComponent(segment).appendingPathComponent("sets").appendingPathComponent(setCode)
    }

    func cardDetailURL(language: CardLanguage, cardID: String) -> URL? {
        guard let segment = pathSegment(for: language) else { return nil }
        return baseURL.appendingPathComponent(segment).appendingPathComponent("cards").appendingPathComponent(cardID)
    }

    private func filteredListURL(languageSegment: String, path: String) -> URL? {
        let url = baseURL.appendingPathComponent(languageSegment).appendingPathComponent(path)
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        components.queryItems = [URLQueryItem(name: "id", value: "not:tcgp")]
        return components.url
    }
}
