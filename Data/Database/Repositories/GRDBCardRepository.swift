import Foundation
import GRDB

final class GRDBCardRepository: CardRepository {
    private let database: AppDatabase
    private let userProfileRepository: any UserProfileRepository
    private let logger: AppLogger?

    init(
        database: AppDatabase,
        userProfileRepository: any UserProfileRepository,
        logger: AppLogger? = nil
    ) {
        self.database = database
        self.userProfileRepository = userProfileRepository
        self.logger = logger
    }

    func cards() async throws -> [PokemonCard] {
        let language = userProfileRepository.load().cardLanguage
        let log = logger
        return try await database.dbWriter.read { db in
            try PokemonCardRecord
                .filter(Column("language") == language.identifier)
                .fetchAll(db)
                .compactMap { record in
                    do {
                        return try PokemonCardRecordMapper.toDomain(record: record)
                    } catch {
                        log?.warning("Card mapping failed for id \(record.id): \(error)")
                        return nil
                    }
                }
        }
    }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        let log = logger
        return try await database.dbWriter.read { db in
            try PokemonCardRecord
                .filter(Column("set_code") == set.code && Column("language") == set.language.identifier)
                .fetchAll(db)
                .compactMap { record in
                    do {
                        return try PokemonCardRecordMapper.toDomain(record: record)
                    } catch {
                        log?.warning("Card mapping failed for id \(record.id): \(error)")
                        return nil
                    }
                }
        }
    }

    func card(id: PokemonCard.ID) async throws -> PokemonCard {
        let language = userProfileRepository.load().cardLanguage
        let log = logger
        guard let card: PokemonCard = try await database.dbWriter.read({ db in
            guard let record = try PokemonCardRecord
                .filter(Column("id") == id && Column("language") == language.identifier)
                .fetchOne(db)
            else { return nil }
            do {
                return try PokemonCardRecordMapper.toDomain(record: record)
            } catch {
                log?.warning("Card mapping failed for id \(record.id): \(error)")
                return nil
            }
        }) else {
            throw GRDBCardRepositoryError.cardNotFound(id: id)
        }
        return card
    }

    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard] {
        let log = logger
        return try await database.dbWriter.read { db in
            try PokemonCardRecord
                .filter(Column("deck_limit_id") == deckLimitID && Column("language") == language.identifier)
                .fetchAll(db)
                .compactMap { record in
                    do {
                        return try PokemonCardRecordMapper.toDomain(record: record)
                    } catch {
                        log?.warning("Card mapping failed for id \(record.id): \(error)")
                        return nil
                    }
                }
        }
    }

    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard] {
        let safeName = name
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
        let log = logger
        return try await database.dbWriter.read { db in
            try PokemonCardRecord
                .filter(
                    sql: "name LIKE ? ESCAPE '\\' AND language = ?",
                    arguments: ["%\(safeName)%", language.identifier]
                )
                .fetchAll(db)
                .compactMap { record in
                    do {
                        return try PokemonCardRecordMapper.toDomain(record: record)
                    } catch {
                        log?.warning("Card mapping failed for id \(record.id): \(error)")
                        return nil
                    }
                }
        }
    }
}

enum GRDBCardRepositoryError: Error {
    case cardNotFound(id: String)
}
