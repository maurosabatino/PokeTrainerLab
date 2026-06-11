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
