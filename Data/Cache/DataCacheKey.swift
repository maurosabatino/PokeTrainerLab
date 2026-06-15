import Foundation

struct DataCacheKey: Hashable {
    let rawValue: String

    static let index = DataCacheKey(rawValue: "index.json")

    static func set(resourcePath: String) -> DataCacheKey {
        DataCacheKey(rawValue: sanitize(resourcePath))
    }

    static func set(resourcePath: String, hash: String) -> DataCacheKey {
        DataCacheKey(rawValue: "\(sanitize(resourcePath))_\(sanitize(hash))")
    }

    static let tcgDexSeriesList = DataCacheKey(rawValue: "tcgdex_series_list")
    static let tcgDexSetsList = DataCacheKey(rawValue: "tcgdex_sets_list")

    static func tcgDexSeries(id: String, language: String = "en") -> DataCacheKey {
        DataCacheKey(rawValue: "tcgdex_series_\(sanitize(language))_\(sanitize(id))")
    }

    static func tcgDexCard(id: String, language: String) -> DataCacheKey {
        DataCacheKey(rawValue: "tcgdex_card_\(sanitize(language))_\(sanitize(id))")
    }

    static func tcgDexSetCardList(setCode: String, language: String) -> DataCacheKey {
        DataCacheKey(rawValue: "tcgdex_set_\(sanitize(language))_\(sanitize(setCode))")
    }

    private static func sanitize(_ value: String) -> String {
        value
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: ".", with: "_")
    }
}
