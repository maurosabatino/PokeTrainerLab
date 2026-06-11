import Foundation

struct MalieCardDTO: Decodable {
    let name: String
    let cardType: String?
    let subtype: String?
    let language: String?
    let foil: MalieFoilDTO?
    let size: String?
    let back: String?
    let regulationMark: String?
    let setIcon: String?
    let collectorNumber: MalieCollectorNumberDTO
    let rarity: MalieRarityDTO?
    let stage: String?
    let stageText: String?
    let hp: Int?
    let types: [String]?
    let weakness: MalieWeaknessDTO?
    let retreat: Int?
    let tags: [String]?
    let text: [MalieCardTextDTO]?
    let ext: MalieExtensionsDTO?
    let images: MalieImagesDTO?

    enum CodingKeys: String, CodingKey {
        case name
        case cardType = "card_type"
        case subtype
        case language = "lang"
        case foil
        case size
        case back
        case regulationMark = "regulation_mark"
        case setIcon = "set_icon"
        case collectorNumber = "collector_number"
        case rarity
        case stage
        case stageText = "stage_text"
        case hp
        case types
        case weakness
        case retreat
        case tags
        case text
        case ext
        case images
    }
}
