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

    private static func sanitize(_ value: String) -> String {
        value
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: ".", with: "_")
    }
}
