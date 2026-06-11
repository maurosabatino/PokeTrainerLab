import Foundation

enum MalieSetIndexLoader {
    static func loadSets(
        resourceName: String = "index",
        language: CardLanguage,
        bundle: Bundle = .main
    ) throws -> [CardSet] {
        let index = try loadIndex(
            resourceName: resourceName,
            bundle: bundle
        )

        let entries = index.setsByLanguage[language.identifier] ?? []

        return entries
            .map { entry in
                MalieSetMapper.map(
                    entry,
                    language: language
                )
            }
            .sorted { lhs, rhs in
                lhs.code < rhs.code
            }
    }

    static func loadIndex(
        resourceName: String = "index",
        bundle: Bundle = .main
    ) throws -> MalieSetIndexDTO {
        let url = try resourceURL(
            resourceName: resourceName,
            bundle: bundle
        )

        let data = try Data(contentsOf: url)

        return try JSONDecoder().decode(
            MalieSetIndexDTO.self,
            from: data
        )
    }

    private static func resourceURL(
        resourceName: String,
        bundle: Bundle
    ) throws -> URL {
        if let url = bundle.url(
            forResource: resourceName,
            withExtension: "json"
        ) {
            return url
        }

        if let url = bundle.url(
            forResource: resourceName,
            withExtension: "json",
            subdirectory: "MockData"
        ) {
            return url
        }

        throw MalieSetIndexLoaderError.resourceNotFound(resourceName)
    }
}
