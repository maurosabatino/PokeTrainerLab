import Foundation

struct SetMetadataCatalogDTO: Decodable {
    let version: Int
    let series: [SeriesMetadataDTO]
}

struct SeriesMetadataDTO: Decodable {
    let id: String
    let names: [String: String]
    let sets: [SetMetadataDTO]
}

struct SetMetadataDTO: Decodable {
    let malieCode: String
    let abbr: String
    let releaseDate: String
    let type: String
    let mainSetCount: Int
    let masterSetVariants: [String]
    let isPrerelease: Bool
    let symbol: String?
    let languages: [String: SetLanguageMetadataDTO]
}

struct SetLanguageMetadataDTO: Decodable {
    let name: String
    let maliePath: String
    let malieHash: String
    let logoURL: String?
}
