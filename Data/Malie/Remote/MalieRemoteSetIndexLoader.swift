import Foundation

struct MalieRemoteSetIndexLoader {
    private let endpointBuilder: MalieEndpointBuilder
    private let httpClient: MalieHTTPClient
    private let cacheStore: MalieCacheStore?

    init(
        endpointBuilder: MalieEndpointBuilder = MalieEndpointBuilder(),
        httpClient: MalieHTTPClient,
        cacheStore: MalieCacheStore? = nil
    ) {
        self.endpointBuilder = endpointBuilder
        self.httpClient = httpClient
        self.cacheStore = cacheStore
    }

    func loadIndex() async throws -> MalieSetIndexDTO {
        let data = try await loadIndexData()

        return try JSONDecoder().decode(
            MalieSetIndexDTO.self,
            from: data
        )
    }

    func loadSets(language: CardLanguage) async throws -> [CardSet] {
        let index = try await loadIndex()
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

    private func loadIndexData() async throws -> Data {
        do {
            let data = try await httpClient.data(
                from: endpointBuilder.indexURL()
            )

            try await cacheStore?.save(
                data,
                for: .index
            )

            return data
        } catch {
            if let cachedData = try await cacheStore?.data(for: .index) {
                return cachedData
            }

            throw error
        }
    }
}
