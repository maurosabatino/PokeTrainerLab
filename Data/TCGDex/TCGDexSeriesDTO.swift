import Foundation

struct TCGDexSeriesListEntryDTO: Decodable {
    let id: String
    let name: String
}

struct TCGDexSeriesDetailDTO: Decodable {
    let id: String
    let name: String
    let sets: [TCGDexSeriesSetStubDTO]?
}

struct TCGDexSeriesSetStubDTO: Decodable {
    let id: String
    let name: String
    let logo: String?
    let symbol: String?
    let abbreviation: String?
    let cardCount: TCGDexSetCardCountDTO?
    let releaseDate: String?
}

struct TCGDexSetCardCountDTO: Decodable {
    let total: Int?
    let official: Int?
    let reverse: Int?
}

// Returned by GET /v2/en/sets — ordered chronologically oldest-first.
struct TCGDexSetListEntryDTO: Decodable {
    let id: String
    let cardCount: TCGDexSetCardCountDTO?
}
