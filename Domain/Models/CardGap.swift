import Foundation

struct CardGap: Hashable {
    let deckLimitID: String
    let name: String
    let required: Int
    let owned: Int

    var missing: Int {
        max(0, required - owned)
    }
}

struct DeckGapAnalysis {
    let gaps: [CardGap]

    var totalRequired: Int {
        gaps.reduce(0) { $0 + $1.required }
    }

    var totalOwned: Int {
        gaps.reduce(0) { $0 + min($1.owned, $1.required) }
    }

    var missingCount: Int {
        gaps.filter { $0.missing > 0 }.count
    }
}
