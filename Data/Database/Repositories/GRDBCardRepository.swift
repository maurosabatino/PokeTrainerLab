import Foundation
import GRDB

final class GRDBCardRepository: CardRepository {
    private let database: AppDatabase
    private let userProfileRepository: any UserProfileRepository

    init(database: AppDatabase, userProfileRepository: any UserProfileRepository) {
        self.database = database
        self.userProfileRepository = userProfileRepository
    }

    func cards() async throws -> [PokemonCard] {
        let language = userProfileRepository.load().cardLanguage
        return try await database.dbWriter.read { db in
            try PokemonCardRecord
                .filter(Column("language") == language.identifier)
                .fetchAll(db)
                .compactMap { record in try? PokemonCardRecordMapper.toDomain(record: record) }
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
        let language = userProfileRepository.load().cardLanguage
        guard let card: PokemonCard = try await database.dbWriter.read({ db in
            guard let record = try PokemonCardRecord
                .filter(Column("id") == id && Column("language") == language.identifier)
                .fetchOne(db)
            else { return nil }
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
