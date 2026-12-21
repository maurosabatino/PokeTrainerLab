/// Finds catalog printings to browse, not substitutes certified legal for a format.
public struct FindCatalogPrintingsUseCase: Sendable {
    public init() {}

    public func execute(for card: PokemonCard, in repository: any CardRepository) async throws -> [PokemonCard] {
        if card.energyDetails?.kind == .basic {
            return try await basicEnergyPrintings(for: card, in: repository)
        }
        let sameName = try await repository.cards(
            matchingDeckLimitID: card.identity.deckLimitID, language: card.language
        )
        let related: [PokemonCard]
        if let id = card.identity.archetypeID {
            related = try await repository.cards(matchingArchetypeIDs: [id], language: card.language)
        } else {
            related = []
        }
        let supporters: [PokemonCard]
        if card.trainerDetails?.subtype == .supporter {
            supporters = try await repository.cards(
                matchingName: CardReprintEquivalence.supporterName(for: card), language: card.language
            )
        } else {
            supporters = []
        }
        var seen = Set<PokemonCard.ID>()
        return (sameName + related + supporters).filter {
            (Self.isSamePhysicalPrinting($0, card) || CardReprintEquivalence.matches(card, $0))
                && seen.insert($0.id).inserted
        }
    }

    /// Includes holo/reverse variants of an exact catalog printing, not other
    /// collector numbers supplied in a navigation snapshot.
    public static func isSamePhysicalPrinting(_ candidate: PokemonCard, _ card: PokemonCard) -> Bool {
        guard candidate.language == card.language, candidate.cardType == card.cardType else { return false }
        if candidate.id == card.id { return true }
        return candidate.setCode == card.setCode
            && !card.collectorNumber.numerator.isEmpty
            && candidate.collectorNumber.numerator == card.collectorNumber.numerator
            && candidate.identity.deckLimitID == card.identity.deckLimitID
    }

    private func basicEnergyPrintings(for card: PokemonCard, in repository: any CardRepository) async throws -> [PokemonCard] {
        // Providers differ on whether Basic is part of the English name.
        // This is a general alias for Basic Energy only, not for Special Energy.
        let id = card.identity.deckLimitID
        let prefix = "decklimit_energy_"
        let basic = "basic-"
        var names: Set<String> = [id]
        if id.hasPrefix(prefix) {
            let name = id.dropFirst(prefix.count)
            let plain = name.hasPrefix(basic) ? name.dropFirst(basic.count) : name
            names.formUnion([prefix + plain, prefix + basic + plain])
        }
        return try await repository.cards(variantIDs: [], deckLimitIDs: names, functionalCardIDs: []).filter {
            $0.language == card.language && $0.cardType == .energy && $0.energyDetails?.kind == .basic
                && names.contains($0.identity.deckLimitID)
        }
    }
}
