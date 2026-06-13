import Foundation

final class MalieRemoteCardSetRepository: CardSetRepository {
    private let loader: MalieRemoteSetIndexLoader

    init(loader: MalieRemoteSetIndexLoader) {
        self.loader = loader
    }

    func sets(language: CardLanguage) async throws -> [CardSet] {
        try await loader.loadSets(language: language)
    }

    func setsBySeries(language: CardLangu   age) async throws -> [(Series, [CardSet])] {
        let allSets = try await sets(language: language)
        let series = Series(id: "remote", name: "All Sets", sortOrder: 0)
        return [(series, allSets)]
    }
}
