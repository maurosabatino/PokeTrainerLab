import Foundation

final class MalieRemoteCardSetRepository: CardSetRepository {
    private let loader: MalieRemoteSetIndexLoader

    init(loader: MalieRemoteSetIndexLoader) {
        self.loader = loader
    }

    func sets(language: CardLanguage) async throws -> [CardSet] {
        try await loader.loadSets(language: language)
    }
}
