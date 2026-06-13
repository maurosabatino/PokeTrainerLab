import Foundation
import GRDB

final class GRDBCardSetRepository: CardSetRepository {
    private let database: AppDatabase

    init(database: AppDatabase) {
        self.database = database
    }

    func sets(language: CardLanguage) async throws -> [CardSet] {
        try await database.dbWriter.read { db in
            let setRecords = try CardSetRecord.fetchAll(db)
            return try setRecords.compactMap { setRecord in
                guard let langRecord = try CardSetLanguageRecord
                    .filter(Column("set_code") == setRecord.code && Column("language") == language.identifier)
                    .fetchOne(db)
                else { return nil }
                return CardSetRecordMapper.toDomain(record: setRecord, language: langRecord)
            }
        }
    }

    func setsBySeries(language: CardLanguage) async throws -> [(Series, [CardSet])] {
        try await database.dbWriter.read { db in
            let seriesRecords = try SeriesRecord.order(Column("sortOrder")).fetchAll(db)
            return try seriesRecords.compactMap { seriesRecord -> (Series, [CardSet])? in
                let namesData = seriesRecord.namesJSON.data(using: .utf8) ?? Data()
                let names = (try? JSONDecoder().decode([String: String].self, from: namesData)) ?? [:]
                let name = names[language.identifier] ?? names["en-US"] ?? seriesRecord.id
                let series = Series(id: seriesRecord.id, name: name, sortOrder: seriesRecord.sortOrder)

                let setRecords = try CardSetRecord
                    .filter(Column("series_id") == seriesRecord.id)
                    .order(Column("sort_order"))
                    .fetchAll(db)

                let sets = try setRecords.compactMap { setRecord -> CardSet? in
                    guard let langRecord = try CardSetLanguageRecord
                        .filter(Column("set_code") == setRecord.code && Column("language") == language.identifier)
                        .fetchOne(db)
                    else { return nil }
                    return CardSetRecordMapper.toDomain(record: setRecord, language: langRecord)
                }

                return sets.isEmpty ? nil : (series, sets)
            }
        }
    }
}
