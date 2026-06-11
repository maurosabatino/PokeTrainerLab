import Foundation

struct ExpansionMetadataPreloadFailure: Hashable {
    let setID: CardSet.ID
    let setCode: String
    let message: String
}
