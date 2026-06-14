import Foundation

enum MalieExpansionLoader {
    static func loadCards(
        resourceName: String,
        bundle: Bundle = .main
    ) throws -> [PokemonCard] {
        let url = try resourceURL(
            resourceName: resourceName,
            bundle: bundle
        )

        let data = try Data(contentsOf: url)
        let cards = try JSONDecoder().decode([MalieCardDTO].self, from: data)

        return cards.map { MalieCardMapper.map($0) }
    }

    static func loadCards(
        resourceNames: [String],
        bundle: Bundle = .main
    ) throws -> [PokemonCard] {
        try resourceNames.flatMap { resourceName in
            try loadCards(
                resourceName: resourceName,
                bundle: bundle
            )
        }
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

        throw MalieExpansionLoaderError.resourceNotFound(resourceName)
    }
}
