import Foundation

protocol CardSetRepository {
    func sets(language: CardLanguage) async throws -> [CardSet]
    func setsBySeries(language: CardLanguage) async throws -> [(Series, [CardSet])]
}
