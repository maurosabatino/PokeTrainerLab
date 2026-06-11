import Foundation

final class MockCardSetRepository: CardSetRepository {
    private let resourceName: String
    private let bundle: Bundle

    init(
        resourceName: String = "index",
        bundle: Bundle = .main
    ) {
        self.resourceName = resourceName
        self.bundle = bundle
    }

    func sets(language: CardLanguage) async throws -> [CardSet] {
        try MalieSetIndexLoader.loadSets(
            resourceName: resourceName,
            language: language,
            bundle: bundle
        )
    }
}
