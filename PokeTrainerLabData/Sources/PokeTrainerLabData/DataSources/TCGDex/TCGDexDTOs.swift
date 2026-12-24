import Foundation

// Internal DTOs — never leaked outside the data source layer. Every field is
// optional because TCGDex omits keys for missing data rather than sending nulls,
// and adding a required field anywhere would crash decoding on real responses.

private struct DynamicCodingKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

struct TCGDexSeriesDTO: Decodable {
    let id: String
    let name: String
    let logo: String?
    let numberOfSet: Int?
}

struct TCGDexSeriesDetailDTO: Decodable {
    let id: String
    let name: String?
    let logo: String?
    let sets: [TCGDexSetListEntryDTO]?
}

struct TCGDexSetListEntryDTO: Decodable {
    let id: String
    let name: String?
    let logo: String?
    let symbol: String?
    let cardCount: TCGDexCardCountDTO?
}

struct TCGDexSetDetailDTO: Decodable {
    let id: String
    let name: String?
    let logo: String?
    let symbol: String?
    let releaseDate: String?
    let cardCount: TCGDexCardCountDTO?
    let abbreviation: TCGDexAbbreviationDTO?
    let serie: TCGDexSeriesRefDTO?
    let legal: TCGDexLegalDTO?
    let cards: [TCGDexCardSummaryDTO]?
}

struct TCGDexCardCountDTO: Decodable {
    let total: Int?
    let official: Int?
}

struct TCGDexAbbreviationDTO: Decodable {
    let official: String?
}

struct TCGDexSeriesRefDTO: Decodable {
    let id: String?
    let name: String?
}

struct TCGDexLegalDTO: Decodable {
    let standard: Bool?
    let expanded: Bool?
}

struct TCGDexCardSummaryDTO: Decodable {
    let id: String?
    let localId: String?
    let name: String?
    let image: String?
}

struct TCGDexCardDetailDTO: Decodable {
    let id: String?
    let localId: String?
    let name: String?
    let image: String?
    let category: String?
    let illustrator: String?
    let rarity: String?
    let hp: Int?
    let evolveFrom: String?
    let stage: String?
    let retreat: Int?
    let description: String?
    let effect: String?
    let dexId: [Int]?
    let types: [String]?
    let regulationMark: String?
    let suffix: String?
    let trainerType: String?
    let energyType: String?
    let abilities: [TCGDexAbilityDTO]?
    let attacks: [TCGDexAttackDTO]?
    let weaknesses: [TCGDexWeaknessDTO]?
    let resistances: [TCGDexWeaknessDTO]?
    let legal: TCGDexLegalDTO?
    let variants: TCGDexVariantsDTO?
    let variantsDetailed: [TCGDexVariantDetailDTO]?
    let set: TCGDexSetRefDTO?
    let pricing: TCGDexPricingDTO?

    enum CodingKeys: String, CodingKey {
        case id, localId, name, image, category, illustrator, rarity, hp
        case evolveFrom, stage, retreat, description, effect, dexId, types
        case regulationMark, suffix, trainerType, energyType, abilities
        case attacks, weaknesses, resistances, legal, variants, set, pricing
        case variantsDetailed = "variants_detailed"
    }
}

struct TCGDexAbilityDTO: Decodable {
    let type: String?
    let name: String?
    let effect: String?
}

struct TCGDexAttackDTO: Decodable {
    let name: String?
    let cost: [String]?
    let damage: TCGDexDamageDTO?
    let effect: String?
}

/// Damage arrives either as Int (`100`) or String (`"100"`, `"30×"`, `"10+"`).
/// Decode both shapes into a canonical string.
struct TCGDexDamageDTO: Decodable, Equatable {
    let rawValue: String?

    init(rawValue: String?) {
        self.rawValue = rawValue
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let int = try? container.decode(Int.self) {
            self.rawValue = String(int)
        } else if let string = try? container.decode(String.self) {
            self.rawValue = string
        } else if container.decodeNil() {
            self.rawValue = nil
        } else {
            self.rawValue = nil
        }
    }
}

struct TCGDexWeaknessDTO: Decodable {
    let type: String?
    let value: String?
}

struct TCGDexVariantsDTO: Decodable {
    let firstEdition: Bool?
    let holo: Bool?
    let normal: Bool?
    let reverse: Bool?
    let wPromo: Bool?
}

struct TCGDexVariantDetailDTO: Decodable {
    let type: String?
    let subtype: String?
    let size: String?
    let stamp: [String]?
    let foil: String?
    let variantId: String?
    let thirdParty: TCGDexVariantThirdPartyDTO?
    let pricing: TCGDexPricingDTO?

    var cardmarketIDSources: Set<Int> {
        Set([thirdParty?.cardmarket, pricing?.cardmarket?.idProduct].compactMap { $0 })
    }
}

struct TCGDexVariantThirdPartyDTO: Decodable {
    let cardmarket: Int?
    var tcgplayer: Int? = nil
    let cardtrader: Int?
}

struct TCGDexSetRefDTO: Decodable {
    let id: String?
    let name: String?
}

struct TCGDexPricingDTO: Decodable {
    let cardmarket: TCGDexCardmarketPricingDTO?
    let tcgplayer: TCGDexTCGPlayerPricingDTO?
}

struct TCGDexCardmarketPricingDTO: Decodable {
    let updated: String?
    let unit: String?
    let idProduct: Int?
    let average: Double?
    let low: Double?
    let trend: Double?
    let average1: Double?
    let average7: Double?
    let average30: Double?
    let averageHolo: Double?
    let lowHolo: Double?
    let trendHolo: Double?
    let average1Holo: Double?
    let average7Holo: Double?
    let average30Holo: Double?

    enum CodingKeys: String, CodingKey {
        case updated
        case unit
        case idProduct
        case average = "avg"
        case low
        case trend
        case average1 = "avg1"
        case average7 = "avg7"
        case average30 = "avg30"
        case averageHolo = "avg-holo"
        case lowHolo = "low-holo"
        case trendHolo = "trend-holo"
        case average1Holo = "avg1-holo"
        case average7Holo = "avg7-holo"
        case average30Holo = "avg30-holo"
    }
}

struct TCGDexTCGPlayerPricingDTO: Decodable {
    let unit: String?
    let updated: String?
    let variants: [String: TCGDexTCGPlayerVariantPricingDTO]

    private enum CodingKeys: String, CodingKey {
        case unit
        case updated
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        let known = try decoder.container(keyedBy: CodingKeys.self)
        self.unit = try known.decodeIfPresent(String.self, forKey: .unit)
        self.updated = try known.decodeIfPresent(String.self, forKey: .updated)

        var collected: [String: TCGDexTCGPlayerVariantPricingDTO] = [:]
        for key in container.allKeys where key.stringValue != "unit" && key.stringValue != "updated" {
            if let value = try? container.decode(TCGDexTCGPlayerVariantPricingDTO.self, forKey: key) {
                collected[key.stringValue] = value
            }
        }
        self.variants = collected
    }
}

struct TCGDexTCGPlayerVariantPricingDTO: Decodable {
    let productID: Int?
    let lowPrice: Double?
    let midPrice: Double?
    let highPrice: Double?
    let marketPrice: Double?
    let directLowPrice: Double?

    enum CodingKeys: String, CodingKey {
        case productID = "productId"
        case lowPrice
        case midPrice
        case highPrice
        case marketPrice
        case directLowPrice
    }
}

// Detail payloads carry their own identity, checked against the request.
// Protocol and conformances live here, beside the DTO declarations, so the
// Sendable conformance is checked in the same file as each struct.
protocol TCGDexDetailDTO: Decodable, Sendable {
    var detailID: String? { get }
}

extension TCGDexSeriesDetailDTO: TCGDexDetailDTO {
    var detailID: String? { id }
}

extension TCGDexSetDetailDTO: TCGDexDetailDTO {
    var detailID: String? { id }
}

extension TCGDexCardDetailDTO: TCGDexDetailDTO {
    var detailID: String? { id }
}
