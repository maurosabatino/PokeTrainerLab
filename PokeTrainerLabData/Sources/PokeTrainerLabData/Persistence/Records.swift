import Foundation
import GRDB

// Internal GRDB records. Never expose outside Persistence — repositories
// return only Domain types.

struct SeriesRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "series"
    var id: String
    var name: String
    var numberOfSet: Int
    var sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case numberOfSet = "number_of_set"
        case sortOrder = "sort_order"
    }
}

struct CardSetRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "card_set"
    var code: String
    var language: String
    var name: String
    var abbreviation: String
    var recordsCount: Int
    var totalCount: Int
    var releaseDate: String?
    var legalStandard: Bool
    var legalExpanded: Bool
    var resourcePath: String
    var hash: String
    var logoURL: String?
    var symbolURL: String?
    var seriesID: String
    var sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case code
        case language
        case name
        case abbreviation
        case recordsCount = "records_count"
        case totalCount = "total_count"
        case releaseDate = "release_date"
        case legalStandard = "legal_standard"
        case legalExpanded = "legal_expanded"
        case resourcePath = "resource_path"
        case hash
        case logoURL = "logo_url"
        case symbolURL = "symbol_url"
        case seriesID = "series_id"
        case sortOrder = "sort_order"
    }
}

struct PokemonCardRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "pokemon_card"
    var id: String
    var language: String
    var setCode: String
    var setAbbreviation: String
    var name: String
    var cardType: String
    var regulationMark: String?
    var collectorNumberFull: String
    var collectorNumberNumerator: String
    var collectorNumberDenominator: String
    var collectorNumberNumeric: Int?
    var rarityDesignation: String?
    var rarityIcon: String?
    var foilType: String?
    var foilMask: String?
    var illustrator: String?
    var variantID: String
    var functionalCardID: String
    var deckLimitID: String
    var localizedNameKey: String
    var archetypeID: String?
    var sourceProvider: String
    var imageFront: String?
    var imageFoil: String?
    var imageEtch: String?
    var pokemonDetailsJSON: String?
    var trainerDetailsJSON: String?
    var energyDetailsJSON: String?
    var ruleMarksJSON: String
    var rulesJSON: String

    enum CodingKeys: String, CodingKey {
        case id
        case language
        case setCode = "set_code"
        case setAbbreviation = "set_abbreviation"
        case name
        case cardType = "card_type"
        case regulationMark = "regulation_mark"
        case collectorNumberFull = "collector_number_full"
        case collectorNumberNumerator = "collector_number_numerator"
        case collectorNumberDenominator = "collector_number_denominator"
        case collectorNumberNumeric = "collector_number_numeric"
        case rarityDesignation = "rarity_designation"
        case rarityIcon = "rarity_icon"
        case foilType = "foil_type"
        case foilMask = "foil_mask"
        case illustrator
        case variantID = "variant_id"
        case functionalCardID = "functional_card_id"
        case deckLimitID = "deck_limit_id"
        case localizedNameKey = "localized_name_key"
        case archetypeID = "archetype_id"
        case sourceProvider = "source_provider"
        case imageFront = "image_front"
        case imageFoil = "image_foil"
        case imageEtch = "image_etch"
        case pokemonDetailsJSON = "pokemon_details_json"
        case trainerDetailsJSON = "trainer_details_json"
        case energyDetailsJSON = "energy_details_json"
        case ruleMarksJSON = "rule_marks_json"
        case rulesJSON = "rules_json"
    }
}

/// Column projection of `pokemon_card` for `CardSummary`: every plain
/// column, none of the `*_json` blobs. Decoded from an explicit
/// `SELECT` column list in `GRDBCardRepository`, so the blobs are
/// never read from disk, let alone decoded (performance audit
/// 2026-12-19). Keep in sync with `CardSummary` and the SELECT list.
struct PokemonCardSummaryRecord: Decodable, FetchableRecord {
    var id: String
    var language: String
    var setCode: String
    var setAbbreviation: String
    var name: String
    var cardType: String
    var regulationMark: String?
    var collectorNumberFull: String
    var collectorNumberNumerator: String
    var collectorNumberDenominator: String
    var collectorNumberNumeric: Int?
    var rarityDesignation: String?
    var rarityIcon: String?
    var foilType: String?
    var foilMask: String?
    var illustrator: String?
    var variantID: String
    var functionalCardID: String
    var deckLimitID: String
    var localizedNameKey: String
    var archetypeID: String?
    var sourceProvider: String
    var imageFront: String?
    var imageFoil: String?
    var imageEtch: String?

    enum CodingKeys: String, CodingKey {
        case id
        case language
        case setCode = "set_code"
        case setAbbreviation = "set_abbreviation"
        case name
        case cardType = "card_type"
        case regulationMark = "regulation_mark"
        case collectorNumberFull = "collector_number_full"
        case collectorNumberNumerator = "collector_number_numerator"
        case collectorNumberDenominator = "collector_number_denominator"
        case collectorNumberNumeric = "collector_number_numeric"
        case rarityDesignation = "rarity_designation"
        case rarityIcon = "rarity_icon"
        case foilType = "foil_type"
        case foilMask = "foil_mask"
        case illustrator
        case variantID = "variant_id"
        case functionalCardID = "functional_card_id"
        case deckLimitID = "deck_limit_id"
        case localizedNameKey = "localized_name_key"
        case archetypeID = "archetype_id"
        case sourceProvider = "source_provider"
        case imageFront = "image_front"
        case imageFoil = "image_foil"
        case imageEtch = "image_etch"
    }
}

struct CardOwnershipRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "card_ownership"
    var variantID: String
    var copiesCount: Int
    var copiesByLanguageJSON: String = "{}"
    /// Schema v2. Epoch for rows migrated from v1 (unknown age).
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case variantID = "variant_id"
        case copiesCount = "copies_count"
        case copiesByLanguageJSON = "copies_by_language_json"
        case updatedAt = "updated_at"
    }
}

struct CardPricingRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "card_pricing"
    var variantID: String
    var language: String
    var sourceProvider: String
    var refreshedAt: String?
    var entriesJSON: String
    var cardmarketProductIDsJSON: String?
    var cardTraderBlueprintIDsJSON: String?

    enum CodingKeys: String, CodingKey {
        case variantID = "variant_id"
        case language
        case sourceProvider = "source_provider"
        case refreshedAt = "refreshed_at"
        case entriesJSON = "entries_json"
        case cardmarketProductIDsJSON = "cardmarket_product_ids_json"
        case cardTraderBlueprintIDsJSON = "cardtrader_blueprint_ids_json"
    }
}
