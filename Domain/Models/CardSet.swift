import Foundation

struct CardSet: Identifiable, Hashable {
    let id: String
    let code: String
    let name: String
    let abbreviation: String
    let language: CardLanguage
    let recordsCount: Int
    let resourcePath: String
    let hash: String
    let logoURL: String?
    let symbolURL: String?
    let seriesID: String
    let sortOrder: Int
}
