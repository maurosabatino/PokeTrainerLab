import Foundation

struct CardIdentity: Hashable {
    let variantID: String
    let functionalCardID: String
    let deckLimitID: String
    let localizedNameKey: String
    let archetypeID: String?
}
