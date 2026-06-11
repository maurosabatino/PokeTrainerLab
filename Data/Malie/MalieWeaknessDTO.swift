import Foundation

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
