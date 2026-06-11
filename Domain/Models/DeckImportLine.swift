import Foundation

struct DeckImportLine: Hashable, Codable {
    let quantity: Int
    let name: String
    let setCode: String
    let collectorNumber: String
    let section: DeckSection
}
