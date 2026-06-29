import Foundation

// Internal Malie DTOs. The on-disk JSON format predates this package's API and
// uses snake_case throughout. All non-id fields are optional because the dataset
// covers cards back to 1999 with widely varying completeness.

struct MalieSetIndexDTO: Decodable {
    /// Keyed by language tag (e.g. "it-IT", "en-US"). Value is the array of sets
    /// known to Malie for that language.
    let setsByLanguage: [String: [MalieSetIndexEntryDTO]]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        var collected: [String: [MalieSetIndexEntryDTO]] = [:]
        for key in container.allKeys {
            if let entries = try? container.decode([MalieSetIndexEntryDTO].self, forKey: key) {
                collected[key.stringValue] = entries
            } else if let entriesByCode = try? container.decode([String: MalieSetIndexEntryDTO].self, forKey: key) {
                collected[key.stringValue] = Array(entriesByCode.values)
            }
        }
        self.setsByLanguage = collected
    }
}

struct MalieSetIndexEntryDTO: Decodable {
    let path: String?
    let name: String?
    let num: Int?
    let hash: String?
    let abbr: String?
}

private struct DynamicCodingKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

struct MalieCardDTO: Decodable {
    let name: String?
    let cardType: String?
    let subtype: String?
    let language: String?
    let regulationMark: String?
    let setIcon: String?
    let stage: String?
    let stageText: String?
    let hp: Int?
    let retreat: Int?
    let types: [String]?
    let weakness: MalieWeaknessDTO?
    let collectorNumber: MalieCollectorNumberDTO?
    let rarity: MalieRarityDTO?
    let foil: MalieFoilDTO?
    let images: MalieImagesDTO?
    let tags: [String]?
    let text: [MalieCardTextDTO]?
    let ext: MalieExtensionsDTO?

    enum CodingKeys: String, CodingKey {
        case name
        case cardType = "card_type"
        case subtype
        case language = "lang"
        case regulationMark = "regulation_mark"
        case setIcon = "set_icon"
        case stage
        case stageText = "stage_text"
        case hp
        case retreat
        case types
        case weakness
        case collectorNumber = "collector_number"
        case rarity
        case foil
        case images
        case tags
        case text
        case ext
    }
}

struct MalieCollectorNumberDTO: Decodable {
    let full: String?
    let numerator: String?
    let denominator: String?
}

struct MalieRarityDTO: Decodable {
    let designation: String?
    let icon: String?
}

struct MalieFoilDTO: Decodable {
    let type: String?
    let mask: String?
}

struct MalieImagesDTO: Decodable {
    let front: String?
    let foil: String?
    let etch: String?

    enum CodingKeys: String, CodingKey {
        case front
        case foil
        case etch
        case tcgl
    }

    enum TCGLCodingKeys: String, CodingKey {
        case png
        case tex
        case jpg
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let flatFront = try container.decodeIfPresent(String.self, forKey: .front)
        let flatFoil = try container.decodeIfPresent(String.self, forKey: .foil)
        let flatEtch = try container.decodeIfPresent(String.self, forKey: .etch)

        if flatFront != nil || flatFoil != nil || flatEtch != nil {
            self.front = flatFront
            self.foil = flatFoil
            self.etch = flatEtch
            return
        }

        guard let tcgl = try? container.nestedContainer(keyedBy: TCGLCodingKeys.self, forKey: .tcgl) else {
            self.front = nil
            self.foil = nil
            self.etch = nil
            return
        }

        let png = try? tcgl.decode(MalieImageVariantDTO.self, forKey: .png)
        let tex = try? tcgl.decode(MalieImageVariantDTO.self, forKey: .tex)
        let jpg = try? tcgl.decode(MalieImageVariantDTO.self, forKey: .jpg)
        self.front = png?.front ?? tex?.front ?? jpg?.front
        self.foil = png?.foil ?? tex?.foil
        self.etch = png?.etch ?? tex?.etch
    }
}

struct MalieImageVariantDTO: Decodable {
    let front: String?
    let foil: String?
    let etch: String?
}

struct MalieCardTextDTO: Decodable {
    let type: String?
    let name: String?
    let value: String?
    let cost: [String]?
    let damage: MalieCardDamage?

    enum CodingKeys: String, CodingKey {
        case kind
        case type
        case name
        case value
        case text
        case cost
        case damage
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decodeIfPresent(String.self, forKey: .kind)
            ?? container.decodeIfPresent(String.self, forKey: .type)
        self.name = try container.decodeIfPresent(String.self, forKey: .name)
        self.value = try container.decodeIfPresent(String.self, forKey: .text)
            ?? container.decodeIfPresent(String.self, forKey: .value)
        self.cost = try container.decodeIfPresent([String].self, forKey: .cost)
        self.damage = try container.decodeIfPresent(MalieCardDamage.self, forKey: .damage)
    }
}

struct MalieCardDamage: Decodable {
    let amount: Int?
    let suffix: String?
}

struct MalieWeaknessDTO: Decodable {
    let types: [String]?
    let operatorSymbol: String?
    let amount: Int?

    enum CodingKeys: String, CodingKey {
        case types
        case operatorSymbol = "operator"
        case amount
    }
}

struct MalieExtensionsDTO: Decodable {
    let tcgl: MalieTCGLExtensionDTO?
}

struct MalieTCGLExtensionDTO: Decodable {
    let cardID: String?
    let archetypeID: String?
    let key: String?

    enum CodingKeys: String, CodingKey {
        case cardID = "card_id"
        case archetypeID = "archetype_id"
        case camelCardID = "cardID"
        case camelArchetypeID = "archetypeID"
        case key
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.cardID = try container.decodeIfPresent(String.self, forKey: .cardID)
            ?? container.decodeIfPresent(String.self, forKey: .camelCardID)
        self.archetypeID = try container.decodeIfPresent(String.self, forKey: .archetypeID)
            ?? container.decodeIfPresent(String.self, forKey: .camelArchetypeID)
        self.key = try container.decodeIfPresent(String.self, forKey: .key)
    }
}
