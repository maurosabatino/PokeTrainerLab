import GRDB

struct CardOwnershipRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "cardOwnership"

    enum CodingKeys: String, CodingKey {
        case variantID = "variant_id"
        case regularCount = "regular_count"
        case foilCount = "foil_count"
        case etchedCount = "etched_count"
    }

    var variantID: String
    var regularCount: Int
    var foilCount: Int
    var etchedCount: Int
}
