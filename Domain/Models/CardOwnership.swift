import Foundation

struct CardOwnership: Codable, Hashable, Identifiable {
    let variantID: String
    var copiesCount: Int

    var id: String {
        variantID
    }

    var isOwned: Bool {
        copiesCount > 0
    }

    init(
        variantID: String,
        copiesCount: Int = 0
    ) {
        self.variantID = variantID
        self.copiesCount = max(0, copiesCount)
    }
}

extension [CardOwnership] {
    func dictionaryByVariantID() -> [String: CardOwnership] {
        Dictionary(uniqueKeysWithValues: map { ($0.variantID, $0) })
    }
}
