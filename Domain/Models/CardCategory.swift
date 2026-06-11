import Foundation

enum CardCategory: Hashable {
    case pokemon(stage: String?)
    case trainer(subtype: String?)
    case energy
    case unknown
}
