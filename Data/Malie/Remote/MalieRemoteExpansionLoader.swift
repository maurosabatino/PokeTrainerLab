import Foundation

struct MalieRemoteExpansionLoader {
    private let endpointBuilder: MalieEndpointBuilder
    private let httpClient: MalieHTTPClient
    private let cacheStore: MalieCacheStore?
    private let logger: AppLogger?

    init(
        endpointBuilder: MalieEndpointBuilder = MalieEndpointBuilder(),
        httpClient: MalieHTTPClient,
        cacheStore: MalieCacheStore? = nil,
        logger: AppLogger? = nil
    ) {
        self.endpointBuilder = endpointBuilder
        self.httpClient = httpClient
        self.cacheStore = cacheStore
        self.logger = logger
    }

    func loadCards(set: CardSet) async throws -> [PokemonCard] {
        logger?.info("Loading Malie set \(set.code) from \(set.resourcePath)")

        let data = try await loadRawData(set: set)

        do {
            let dtos = try JSONDecoder().decode(
                [MalieCardDTO].self,
                from: data
            )

            let cards = dtos.map { MalieCardMapper.map($0) }

            logger?.info("Loaded \(cards.count) cards for set \(set.code)")

            return cards
        } catch {
            logger?.error("Failed decoding set \(set.code) at \(set.resourcePath): \(error)")
            throw error
        }
    }

    func loadRawData(set: CardSet) async throws -> Data {
        let cacheKey = MalieCacheKey.set(
            resourcePath: set.resourcePath,
            hash: set.hash
        )

        if let cachedData = try await cacheStore?.data(for: cacheKey) {
            logger?.info("Loaded Malie set \(set.resourcePath) from cache")
            return cachedData
        }

        do {
            logger?.debug("Downloading Malie set \(set.resourcePath)")

            let data = try await httpClient.data(
                from: endpointBuilder.setURL(
                    resourcePath: set.resourcePath
                )
            )

            try await cacheStore?.save(
                data,
                for: cacheKey
            )

            logger?.debug("Cached Malie set \(set.resourcePath)")

            return data
        } catch {
            logger?.warning("Remote load failed for \(set.resourcePath). Trying fallback cache. Error: \(error)")

            if let legacyCachedData = try await cacheStore?.data(for: .set(resourcePath: set.resourcePath)) {
                logger?.warning("Loaded Malie set \(set.resourcePath) from legacy cache")
                return legacyCachedData
            }

            logger?.error("No cached data available for \(set.resourcePath)")
            throw error
        }
    }
}
