import Foundation

struct CardSourceMetadata: Hashable {
    let provider: CardSourceProvider
    let rawTags: [String]
    let rawSubtype: String?
}

enum CardSourceProvider: String, Hashable {
    case malie
    case tcgDex
}
