import GRDB

struct CardSetRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "cardSet"

    enum CodingKeys: String, CodingKey {
        case code
        case seriesID = "series_id"
        case abbr
        case releaseDate = "release_date"
        case type
        case mainSetCount = "main_set_count"
        case masterSetVariantsJSON = "master_set_variants_json"
        case isPrerelease = "is_prerelease"
        case symbolURL = "symbol_url"
        case syncVersion = "sync_version"
        case sortOrder = "sort_order"
    }

    var code: String
    var seriesID: String
    var abbr: String
    var releaseDate: String
    var type: String
    var mainSetCount: Int
    var masterSetVariantsJSON: String
    var isPrerelease: Bool
    var symbolURL: String?
    var syncVersion: Int
    var sortOrder: Int
}
