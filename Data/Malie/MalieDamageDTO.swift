import Foundation

struct MalieDamageDTO: Decodable {
    let amount: Int?
    let rawValue: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if let intValue = try? container.decode(Int.self) {
            amount = intValue
            rawValue = String(intValue)
            return
        }

        if let stringValue = try? container.decode(String.self) {
            amount = Int(stringValue)
            rawValue = stringValue
            return
        }

        let keyedContainer = try decoder.container(keyedBy: CodingKeys.self)
        amount = try keyedContainer.decodeIfPresent(Int.self, forKey: .amount)
        rawValue = try keyedContainer.decodeIfPresent(String.self, forKey: .rawValue)
    }

    enum CodingKeys: String, CodingKey {
        case amount
        case rawValue = "raw"
    }
}
