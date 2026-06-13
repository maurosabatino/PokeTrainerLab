import Foundation

enum PokemonCardRecordMapper {
    static func toDomain(record: PokemonCardRecord) throws -> PokemonCard {
        let data = Data(record.cardDataJSON.utf8)
        let dto = try JSONDecoder().decode(MalieCardDTO.self, from: data)
        return MalieCardMapper.map(dto)
    }
}
