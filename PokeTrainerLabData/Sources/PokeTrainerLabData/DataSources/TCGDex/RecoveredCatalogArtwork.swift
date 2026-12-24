import Foundation
import PokeTrainerLabDomain

/// Exact-printing artwork recovered from the verified QA resources. No name or
/// illustration matching: keys are scoped to catalog, language and number.
/// The original index is retained byte-for-byte; only direct HTTPS assets
/// from known providers are eligible at runtime (no viewer/redirect APIs).
enum RecoveredCatalogArtwork {
    private static let store = CatalogArtworkStore.shared
    private static let allowedHosts: Set<String> = [
        "img.cardcorpus.com", "assets.tcgdex.net", "images.pokemontcg.io",
        "cdn.pokemon-france.com", "www.pokemon.com", "s3.limitlesstcg.com",
        "limitlesstcg.nyc3.cdn.digitaloceanspaces.com", "pokeka-chart.com", "pcg-search.com",
        "media.pokumon.com"
    ]

    private static func asset(_ value: String) -> URL? {
        guard let url = URL(string: value), url.scheme == "https",
              url.user == nil, url.password == nil, url.fragment == nil,
              let host = url.host, allowedHosts.contains(host.lowercased()) else { return nil }
        if host == "pokeka-chart.com", !url.path.hasPrefix("/assets/card-images/") { return nil }
        if host == "pcg-search.com", !url.path.hasPrefix("/img/") { return nil }
        if host == "media.pokumon.com" {
            guard url.query == nil,
                  url.path.range(of: #"^/card-images/special-print-[0-9]{8}/[0-9]+[.]webp$"#,
                                 options: .regularExpression) != nil else { return nil }
        }
        return url
    }

    private static func normalizedNumber(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }) else { return value }
        let stripped = String(value.drop(while: { $0 == "0" }))
        return stripped.isEmpty ? "0" : stripped
    }

    private static func repairURLs(set: String, number: String, language: CardLanguage) -> [URL] {
        let shard = store.shard(language: language.identifier, code: set.lowercased())
        let key = "\(language.identifier)|\(set.lowercased())|\(normalizedNumber(number))"
        return (shard?.cards[key] ?? []).compactMap(asset)
    }

    static func brandingURLs(set: String, language: CardLanguage) -> [URL] {
        let shard = store.shard(language: language.identifier, code: set.lowercased())
        return (shard?.branding["\(language.identifier)|\(set.lowercased())"] ?? []).compactMap { raw in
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
        let set = set.lowercased()
        let exact = "\(set)-\(number.lowercased())"
        if let shard = lookupShard(language: .english, key: exact), let value = shard.englishEntries[exact], let url = asset(value) { return url }
        let canonical = "\(set)-\(normalizedNumber(number))"
        guard let shard = lookupShard(language: .english, key: canonical), !shard.ambiguousNumericKeys.contains(canonical) else { return nil }
        return (shard.englishEntries[canonical] ?? shard.numericAliases[canonical]).flatMap(asset)
    }

    private static func lookupShard(language: CardLanguage, key: String) -> CatalogArtworkShard? {
        guard let code = CatalogArtworkShard.lookupSet(for: key) else { return nil }
        return store.shard(language: language.identifier, code: code)
    }

    private static func localArtwork(set: String, number: String, language: CardLanguage) -> URL? {
        if let url = repairURLs(set: set, number: number, language: language).first { return url }
        let key = "\(set.lowercased())-\(number.lowercased())"
        let canonical = "\(set.lowercased())-\(normalizedNumber(number))"
        let exact = lookupShard(language: language, key: key)?.localizedEntries[key]
        return (exact ?? lookupShard(language: language, key: canonical)?.localizedEntries[canonical]).flatMap(asset)
    }

    /// Recovered variant-specific references can be localized separately
    /// from the card. Do not select a base English image for an edition ID.
    private static func printingArtwork(set: String, number: String, language: CardLanguage, variantID: String) -> URL? {
        let key = "\(language.identifier)|\(set.lowercased())|\(normalizedNumber(number))|\(variantID)"
        return store.shard(language: language.identifier, code: set.lowercased())?.printings[key]?.compactMap(asset).first
    }

    private static func englishVariantID(_ variantID: String, language: CardLanguage) -> String? {
        guard language != .english, language.isInternationalDeckLanguage,
              let separator = variantID.range(of: "__"),
              !variantID[separator.upperBound...].isEmpty else { return nil }
        let base = String(variantID[..<separator.lowerBound])
        let locale = "_\(language.identifier)"
        guard base.hasSuffix(locale) else { return nil }
        return String(base.dropLast(locale.count)) + "_\(CardLanguage.english.identifier)" + String(variantID[separator.lowerBound...])
    }

    static func images(
        upstream: URL?, provider: CardSourceProvider?, set: String, number: String,
        language: CardLanguage, variantID: String? = nil, foil: URL? = nil, etch: URL? = nil
    ) -> CardImages {
        let original = VerifiedCatalogArtwork.frontURL(upstream, provider: provider,
            setCode: set, collectorNumber: number, language: language)
        guard provider == .tcgDex else { return CardImages(front: original, foil: foil, etch: etch) }
        // An edition-specific image is never reused on a sibling finish.
        if let variantID {
            if let exact = printingArtwork(set: set, number: number, language: language, variantID: variantID) {
                return CardImages(front: exact, foil: foil, etch: etch, artworkLanguage: language)
            }
            // An authentic English edition-specific image is preferable
            // to a localized base card that lacks the selected stamp.
            // Preserve the actual artwork language for the detail badge.
            if let englishID = englishVariantID(variantID, language: language),
               let exact = printingArtwork(set: set, number: number, language: .english, variantID: englishID) {
                // A proof of the front does not verify the optical layers
                // of a different language/finish. Do not reuse those masks.
                return CardImages(front: exact, artworkLanguage: .english)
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
