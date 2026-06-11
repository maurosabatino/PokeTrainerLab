import Foundation

struct MalieExtensionsDTO: Decodable {
    let tcgl: MalieTCGLExtensionDTO?
}

struct MalieTCGLExtensionDTO: Decodable {
    let cardID: String?
    let longFormID: String?
    let archetypeID: String?
    let releaseDate: String?
    let key: String?

    enum CodingKeys: String, CodingKey {
        case cardID
        case longFormID
        case archetypeID
        case releaseDate = "reldate"
        case key
    }
}
