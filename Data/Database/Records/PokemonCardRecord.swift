import GRDB

struct PokemonCardRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "pokemonCard"

    enum CodingKeys: String, CodingKey {
        case id
        case setCode = "set_code"
        case language
        case deckLimitID = "deck_limit_id"
        case name
        case cardType = "card_type"
        case regulationMark = "regulation_mark"
        case foilType = "foil_type"
        case foilMask = "foil_mask"
        case cardDataJSON = "card_data_json"
        case sourceProvider = "source_provider"
    }

    var id: String
    var setCode: String
    var language: String
    var deckLimitID: String
    var name: String
    var cardType: String
    var regulationMark: String?
    var foilType: String?
    var foilMask: String?
    var cardDataJSON: String
    var sourceProvider: String
}
