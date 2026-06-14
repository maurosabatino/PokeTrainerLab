import Foundation

enum CardSetRecordMapper {
    static func toDomain(record: CardSetRecord, language: CardSetLanguageRecord) -> CardSet {
        CardSet(
            id: "\(record.code)_\(language.language)",
            code: record.code,
            name: language.name,
            abbreviation: record.abbr,
            language: CardLanguage(identifier: language.language),
            recordsCount: record.mainSetCount,
            resourcePath: language.maliePath,
            hash: language.malieHash,
            logoURL: language.logoURL,
            symbolURL: record.symbolURL,
            seriesID: record.seriesID,
            sortOrder: record.sortOrder
        )
    }
}
