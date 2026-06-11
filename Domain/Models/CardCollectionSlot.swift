import Foundation

struct CardCollectionSlot: Identifiable, Hashable {
    let identity: CollectionSlotIdentity
    let representativeCard: PokemonCard
    let variants: [PokemonCard]

    var id: String {
        identity.rawValue
    }

    var variantsCount: Int {
        variants.count
    }

    var hasMultipleVariants: Bool {
        variants.count > 1
    }
}
