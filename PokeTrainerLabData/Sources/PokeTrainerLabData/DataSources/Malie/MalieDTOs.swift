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
            // Malie has historically shipped the per-language map either as an array
            // OR as a dict keyed by set code. Tolerate both.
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
    let language: String?
    let regulationMark: String?
    let stage: String?
    let stageText: String?
    let hp: Int?
    let retreat: Int?
    let types: [String]?
    let collectorNumber: MalieCollectorNumberDTO?
    let rarity: MalieRarityDTO?
    let foil: MalieFoilDTO?
    let images: MalieImagesDTO?
    let text: [MalieCardTextDTO]?
    let ext: MalieExtensionsDTO?

    enum CodingKeys: String, CodingKey {
        case name
        case cardType = "card_type"
        case language = "lang"
        case regulationMark = "regulation_mark"
        case stage
        case stageText = "stage_text"
        case hp
        case retreat
        case types
        case collectorNumber = "collector_number"
        case rarity
        case foil
        case images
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
}

struct MalieCardTextDTO: Decodable {
    let type: String?
    let name: String?
    let value: String?
    let cost: [String]?
    let damage: String?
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
        case key
    }
}
