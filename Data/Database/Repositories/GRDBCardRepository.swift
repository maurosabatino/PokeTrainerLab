import Foundation
import GRDB

final class GRDBCardRepository: CardRepository {
    private let database: AppDatabase

    init(database: AppDatabase) {
        self.database = database
    }

    func cards() async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            try PokemonCardRecord.fetchAll(db).compactMap { record in
                try? PokemonCardRecordMapper.toDomain(record: record)
            }
        }
    }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            try PokemonCardRecord
                .filter(Column("set_code") == set.code && Column("language") == set.language.identifier)
                .fetchAll(db)
                .compactMap { record in try? PokemonCardRecordMapper.toDomain(record: record) }
        }
    }

    func card(id: PokemonCard.ID) async throws -> PokemonCard {
        guard let card: PokemonCard = try await database.dbWriter.read({ db in
            guard let record = try PokemonCardRecord.fetchOne(db, key: id) else { return nil }
            return try? PokemonCardRecordMapper.toDomain(record: record)
        }) else {
            throw GRDBCardRepositoryError.cardNotFound(id: id)
        }
        return card
    }

    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            try PokemonCardRecord
                .filter(Column("deck_limit_id") == deckLimitID && Column("language") == language.identifier)
                .fetchAll(db)
                .compactMap { record in try? PokemonCardRecordMapper.toDomain(record: record) }
        }
    }

    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            try PokemonCardRecord
                .filter(Column("name").like("%\(name)%") && Column("language") == language.identifier)
                .fetchAll(db)
                .compactMap { record in try? PokemonCardRecordMapper.toDomain(record: record) }
        }
    }
}

enum GRDBCardRepositoryError: Error {
    case cardNotFound(id: String)
}
