import Foundation

enum PokemonCardRecordMapper {
    private static let decoder = JSONDecoder()

    static func toDomain(record: PokemonCardRecord) throws -> PokemonCard {
        let data = Data(record.cardDataJSON.utf8)
        let dto = try decoder.decode(MalieCardDTO.self, from: data)
        return MalieCardMapper.map(dto)
    }
}
