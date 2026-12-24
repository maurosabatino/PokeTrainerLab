import Foundation

/// Localized species names (not TCG name/form/finish names), indexed by
/// National Pokédex number. Loaded once, with no network or per-cell work.
public enum PokedexSpeciesNames {
    private static let table: [String: [String: String]] = {
        guard let url = Bundle.module.url(forResource: "PokedexSpeciesNames", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: [String: String]].self, from: data)) ?? [:]
    }()

    public static func name(dexID: Int, languageCode: String) -> String? {
        let tag = languageCode.lowercased().replacingOccurrences(of: "_", with: "-")
        let language = tag.split(separator: "-").first.map(String.init) ?? tag
        let key = String(dexID)
        return table[tag]?[key] ?? table[language]?[key] ?? table["en"]?[key]
    }
}
