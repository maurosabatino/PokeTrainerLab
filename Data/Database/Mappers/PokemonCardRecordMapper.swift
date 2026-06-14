import Foundation

enum PokemonCardRecordMapper {
    private static let decoder = JSONDecoder()

    static func toDomain(record: PokemonCardRecord, abbreviation: String = "") throws -> PokemonCard {
        let data = Data(record.cardDataJSON.utf8)
        switch record.sourceProvider {
        case CardSourceProvider.tcgDex.rawValue:
            let dto = try decoder.decode(TCGDexCardDTO.self, from: data)
            return TCGDexCardMapper.map(
                dto,
                variantID: record.id,
                setCode: record.setCode,
                language: CardLanguage(identifier: record.language),
                abbreviation: abbreviation
            )
        default:
            let dto = try decoder.decode(MalieCardDTO.self, from: data)
            return MalieCardMapper.map(dto, setAbbreviation: abbreviation)
        }
    }
}
