import Foundation

protocol CardSetRepository {
    func sets(language: CardLanguage) async throws -> [CardSet]
}
