import Foundation

struct MalieCacheKey: Hashable {
    let rawValue: String

    static let index = MalieCacheKey(rawValue: "index.json")

    static func set(resourcePath: String) -> MalieCacheKey {
        MalieCacheKey(
            rawValue: sanitize(resourcePath)
        )
    }

    static func set(
        resourcePath: String,
        hash: String
    ) -> MalieCacheKey {
        MalieCacheKey(
            rawValue: "\(sanitize(resourcePath))_\(sanitize(hash))"
        )
    }

    static func tcgDexCard(id: String, language: String) -> MalieCacheKey {
        MalieCacheKey(rawValue: "tcgdex_card_\(sanitize(language))_\(sanitize(id))")
    }

    static func tcgDexSetCardList(setCode: String, language: String) -> MalieCacheKey {
        MalieCacheKey(rawValue: "tcgdex_set_\(sanitize(language))_\(sanitize(setCode))")
    }

    private static func sanitize(_ value: String) -> String {
        value
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: ".", with: "_")
    }
}
