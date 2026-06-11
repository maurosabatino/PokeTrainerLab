import Foundation

struct MalieCardTextDTO: Decodable {
    let kind: String
    let name: String?
    let text: String?
    let cost: [String]?
    let damage: MalieDamageDTO?
}
