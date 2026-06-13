import GRDB

struct SeriesRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "series"

    var id: String
    var namesJSON: String
    var sortOrder: Int
}
