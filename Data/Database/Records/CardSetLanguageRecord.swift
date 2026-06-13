import GRDB

struct CardSetLanguageRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "cardSetLanguage"

    enum CodingKeys: String, CodingKey {
        case setCode = "set_code"
        case language
        case name
        case maliePath = "malie_path"
        case malieHash = "malie_hash"
        case logoURL = "logo_url"
    }

    var setCode: String
    var language: String
    var name: String
    var maliePath: String
    var malieHash: String
    var logoURL: String?
}
