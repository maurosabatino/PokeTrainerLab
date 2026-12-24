import PokeTrainerLabDomain

/// Stable index of the fullscreen's numbered printings and their finishes.
/// Built once per viewer input, not per motion frame. Indexes point back to
/// the original options so the exact physical variant remains authoritative.
struct CardFullscreenPrintingIndex {
    let groups: [CardPrintingGroup]
    private let identityByIndex: [CardPrintingIdentity]
    private let indicesByPrinting: [CardPrintingIdentity: [Int]]

    init(options: [CardFullscreenVariantOption]) {
        let groups = CardPrintingGroup.grouped(options.map(\.card))
        let keys = options.map { CardPrintingIdentity(card: $0.card) }
        let rawIndices = Dictionary(grouping: options.indices, by: { keys[$0] })
        self.groups = groups
        identityByIndex = keys
        indicesByPrinting = Dictionary(uniqueKeysWithValues: groups.map { group in
            let indices = rawIndices[group.id] ?? []
            let byID = Dictionary(
                indices.map { (options[$0].card.identity.variantID, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            return (group.id, group.variants.compactMap { byID[$0.identity.variantID] })
        })
    }

    func identity(at index: Int) -> CardPrintingIdentity {
        identityByIndex[index]
    }

    func variantIndices(at index: Int) -> [Int] {
        indicesByPrinting[identity(at: index)] ?? [index]
    }

    func nextVariantIndex(after index: Int, by delta: Int) -> Int? {
        let indices = variantIndices(at: index)
        guard indices.count > 1, let local = indices.firstIndex(of: index) else { return nil }
        let next = (local + delta % indices.count + indices.count) % indices.count
        return indices[next]
    }

    func index(for printing: CardPrintingIdentity, preferred: Int?) -> Int? {
        guard let indices = indicesByPrinting[printing] else { return nil }
        if let preferred, indices.contains(preferred) { return preferred }
        return indices.first
    }
}
