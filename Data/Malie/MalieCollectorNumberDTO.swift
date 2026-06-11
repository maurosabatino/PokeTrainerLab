import Foundation

struct MalieCollectorNumberDTO: Decodable {
    let full: String
    let numerator: String?
    let denominator: String?
    let numeric: Int?
}
