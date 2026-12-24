import Foundation
import PokeTrainerLabDomain

/// Wire shapes for CardTrader API v2. Decoding is deliberately
/// tolerant (optional fields, string-or-number properties) because the
/// public documentation does not pin every field; anything unreadable
/// degrades to nil and the domain layer stays honest about it.

struct CardTraderInfoDTO: Decodable {
    let username: String?

    private enum CodingKeys: String, CodingKey {
        case username, name, user
    }

    private struct UserDTO: Decodable {
        let username: String?
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let direct = try container.decodeIfPresent(String.self, forKey: .username) {
            username = direct
        } else if let user = try container.decodeIfPresent(UserDTO.self, forKey: .user) {
            username = user.username
        } else {
            username = try container.decodeIfPresent(String.self, forKey: .name)
        }
    }
}

struct CardTraderProductDTO: Decodable {
    let blueprintID: Int?
    let price: PriceDTO?
    let quantity: Int?
    let graded: Bool?
    let bundleSize: Int?
    let propertiesHash: [String: FlexibleString]?
    let user: UserDTO?

    struct PriceDTO: Decodable {
        let cents: Int?
        let currency: String?
    }

    struct UserDTO: Decodable {
        let username: String?
        let canSellViaHub: Bool?

        private enum CodingKeys: String, CodingKey {
            case username
            case canSellViaHub = "can_sell_via_hub"
        }
    }

    private enum CodingKeys: String, CodingKey {
        case blueprintID = "blueprint_id"
        case price, quantity, user, graded
        case bundleSize = "bundle_size"
        case propertiesHash = "properties_hash"
    }

    func offer(fallbackBlueprintID: Int) -> CardTraderOffer {
        CardTraderOffer(
            blueprintID: blueprintID ?? fallbackBlueprintID,
            priceCents: price?.cents ?? -1,
            currencyCode: price?.currency ?? "",
            quantity: quantity ?? 0,
            rawCondition: propertiesHash?["condition"]?.value,
            rawLanguage: propertiesHash?["pokemon_language"]?.value
                ?? propertiesHash?["language"]?.value,
            sellerUsername: user?.username,
            isZeroEligible: user?.canSellViaHub == true && graded != true && (bundleSize ?? 1) == 1
        )
    }
}

/// `properties_hash` values are usually strings but can be numbers or
/// booleans for other games; keep the string form when there is one.
struct FlexibleString: Decodable {
    let value: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            value = string
        } else if let int = try? container.decode(Int.self) {
            value = String(int)
        } else if let bool = try? container.decode(Bool.self) {
            value = bool ? "true" : "false"
        } else {
            value = nil
        }
    }
}

struct CardTraderGameDTO: Decodable {
    let id: Int
    let name: String
}

struct CardTraderExpansionDTO: Decodable {
    let id: Int
    let name: String
    let code: String?
    let gameID: Int?

    private enum CodingKeys: String, CodingKey {
        case id, name, code
        case gameID = "game_id"
    }

    var expansion: CardTraderExpansion {
        CardTraderExpansion(id: id, name: name, code: code, gameID: gameID)
    }
}

struct CardTraderExpansionsDTO: Decodable {
    let expansions: [CardTraderExpansionDTO]
}

struct CardTraderBlueprintDTO: Decodable {
    let id: Int
    let name: String
    let expansionID: Int?
    let collectorNumber: String?
    let version: String?
    let cardmarketIDs: Set<Int>?
    let tcgPlayerID: Int?

    private enum CodingKeys: String, CodingKey {
        case id, name, version
        case expansionID = "expansion_id"
        case collectorNumber = "collector_number"
        case number
        case fixedProperties = "fixed_properties"
        case cardmarketIDs = "card_market_ids"
        case tcgPlayerID = "tcg_player_id"
    }

    private struct FixedPropertiesDTO: Decodable {
        let collectorNumber: String?

        private enum CodingKeys: String, CodingKey {
            case collectorNumber = "collector_number"
            case number
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            collectorNumber = try container.decodeIfPresent(
                FlexibleString.self, forKey: .collectorNumber
            )?.value ?? container.decodeIfPresent(
                FlexibleString.self, forKey: .number
            )?.value
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        expansionID = try container.decodeIfPresent(Int.self, forKey: .expansionID)
        version = try container.decodeIfPresent(String.self, forKey: .version)
        cardmarketIDs = (try? container.decodeIfPresent([FlexibleString].self, forKey: .cardmarketIDs))
            .map { Set($0.compactMap { $0.value.flatMap(Int.init) }.filter { $0 > 0 }) }
        tcgPlayerID = (try? container.decodeIfPresent(FlexibleString.self, forKey: .tcgPlayerID))?
            .value.flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }
        let direct = try container.decodeIfPresent(
            FlexibleString.self, forKey: .collectorNumber
        )?.value ?? container.decodeIfPresent(
            FlexibleString.self, forKey: .number
        )?.value
        if let direct {
            collectorNumber = direct
        } else {
            // Tolerate any other shape: a missing number degrades the
            // match to name+set, it must not fail the whole export.
            let fixed = try? container.decodeIfPresent(
                FixedPropertiesDTO.self, forKey: .fixedProperties
            )
            collectorNumber = fixed?.collectorNumber
        }
    }

    func blueprint(fallbackExpansionID: Int) -> CardTraderBlueprint {
        CardTraderBlueprint(
            id: id, name: name,
            expansionID: expansionID ?? fallbackExpansionID,
            collectorNumber: collectorNumber, version: version,
            cardmarketIDs: cardmarketIDs, tcgPlayerID: tcgPlayerID
        )
    }
}

struct CardTraderBlueprintsDTO: Decodable {
    let blueprints: [CardTraderBlueprintDTO]
}
