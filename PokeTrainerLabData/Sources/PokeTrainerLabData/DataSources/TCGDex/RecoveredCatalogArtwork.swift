import Foundation
import PokeTrainerLabDomain

/// Exact-printing artwork recovered from the verified QA resources. No name or
/// illustration matching: keys are scoped to catalog, language and number.
/// The original index is retained byte-for-byte; only direct HTTPS assets
/// from known providers are eligible at runtime (no viewer/redirect APIs).
enum RecoveredCatalogArtwork {
    private struct Repair: Decodable {
        let schemaVersion: Int
        let cards: [String: [String]]
        let branding: [String: [String]]
        let printings: [String: [String]]?
    }
    private struct English: Decodable {
        let schemaVersion: Int
        let entries: [String: String]
        let numericAliases: [String: String]
        let ambiguousNumericKeys: [String]
    }
    private struct Localized: Decodable {
        let schemaVersion: Int
        let entries: [String: [String: String]]
    }
    private static let repair: Repair? = load("catalog-repair-v1")
    private static let english: English? = load("english-artwork-v1")
    private static let localized: Localized? = load("localized-artwork-v1")
    private static let allowedHosts: Set<String> = [
        "img.cardcorpus.com", "assets.tcgdex.net", "images.pokemontcg.io",
        "cdn.pokemon-france.com", "www.pokemon.com", "s3.limitlesstcg.com",
        "limitlesstcg.nyc3.cdn.digitaloceanspaces.com", "pokeka-chart.com", "pcg-search.com"
    ]

    private static func load<T: Decodable>(_ resource: String) -> T? {
        guard let url = Bundle.module.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func asset(_ value: String) -> URL? {
        guard let url = URL(string: value), url.scheme == "https",
              url.user == nil, url.password == nil, url.fragment == nil,
              let host = url.host, allowedHosts.contains(host.lowercased()) else { return nil }
        if host == "pokeka-chart.com", !url.path.hasPrefix("/assets/card-images/") { return nil }
        if host == "pcg-search.com", !url.path.hasPrefix("/img/") { return nil }
        return url
    }

    private static func normalizedNumber(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }) else { return value }
        let stripped = String(value.drop(while: { $0 == "0" }))
        return stripped.isEmpty ? "0" : stripped
    }

    private static func repairURLs(set: String, number: String, language: CardLanguage) -> [URL] {
        guard repair?.schemaVersion == 1 else { return [] }
        let key = "\(language.identifier)|\(set.lowercased())|\(normalizedNumber(number))"
        return (repair?.cards[key] ?? []).compactMap(asset)
    }

    static func brandingURLs(set: String, language: CardLanguage) -> [URL] {
        guard repair?.schemaVersion == 1 else { return [] }
        return (repair?.branding["\(language.identifier)|\(set.lowercased())"] ?? []).compactMap { raw in
            if language == .japanese, let url = URL(string: raw),
               url.scheme == "https", url.host == "www.pokemon-card.com",
               url.user == nil, url.password == nil, url.fragment == nil, url.query == nil,
               (url.path.hasPrefix("/products/") || url.path.hasPrefix("/assets/images/products/")),
               ["jpg", "jpeg", "png", "webp"].contains(url.pathExtension.lowercased()) {
                // Product art from the official Japanese catalogue, not a card scan.
                return url
            }
            return asset(raw)
        }
    }

    private static func englishURL(set: String, number: String) -> URL? {
        guard let english, english.schemaVersion == 1 else { return nil }
        let set = set.lowercased()
        let exact = "\(set)-\(number.lowercased())"
        if let value = english.entries[exact], let url = asset(value) { return url }
        let canonical = "\(set)-\(normalizedNumber(number))"
        guard !english.ambiguousNumericKeys.contains(canonical) else { return nil }
        return (english.entries[canonical] ?? english.numericAliases[canonical]).flatMap(asset)
    }

    private static func localArtwork(set: String, number: String, language: CardLanguage) -> URL? {
        if let url = repairURLs(set: set, number: number, language: language).first { return url }
        guard localized?.schemaVersion == 1 else { return nil }
        let key = "\(set.lowercased())-\(number.lowercased())"
        let canonical = "\(set.lowercased())-\(normalizedNumber(number))"
        let entries = localized?.entries[language.identifier]
        return (entries?[key] ?? entries?[canonical]).flatMap(asset)
    }

    static func images(
        upstream: URL?, provider: CardSourceProvider?, set: String, number: String,
        language: CardLanguage, variantID: String? = nil, foil: URL? = nil, etch: URL? = nil
    ) -> CardImages {
        let original = VerifiedCatalogArtwork.frontURL(upstream, provider: provider,
            setCode: set, collectorNumber: number, language: language)
        guard provider == .tcgDex else { return CardImages(front: original, foil: foil, etch: etch) }
        // An edition-specific image is never reused on a sibling finish.
        if repair?.schemaVersion == 1, let variantID {
            let key = "\(language.identifier)|\(set.lowercased())|\(normalizedNumber(number))|\(variantID)"
            if let exact = repair?.printings?[key]?.compactMap(asset).first {
                return CardImages(front: exact, foil: foil, etch: etch, artworkLanguage: language)
            }
        }
        if let exact = localArtwork(set: set, number: number, language: language) {
            return CardImages(front: exact, foil: foil, etch: etch, artworkLanguage: language)
        }
        // Asian catalog printings are independent; never substitute a Western card.
        guard language != .japanese, language != .korean, language != .chinese else {
            return CardImages(front: original, foil: foil, etch: etch)
        }
        let englishRepair = repairURLs(set: set, number: number, language: .english).first
        let fallback = englishRepair ?? englishURL(set: set, number: number)
        let isEnglishUpstream = (original?.host == "assets.tcgdex.net" && original?.path.hasPrefix("/en/") == true)
            || (original != nil && original == fallback)
        // Prefer a present localized reference. Even a verified English repair
        // is not proof that a future localized scan cannot become available.
        if let original, !isEnglishUpstream || language == .english {
            return CardImages(front: original, foil: foil, etch: etch,
                englishFallback: language == .english ? nil : fallback)
        }
        let chosen = fallback ?? original
        return CardImages(front: chosen, foil: foil, etch: etch,
            artworkLanguage: chosen == nil ? nil : .english)
    }
}
