/// Finds catalog printings to browse, not substitutes certified legal for a format.
public struct FindCatalogPrintingsUseCase: Sendable {
    public init() {}

    public func execute(for card: PokemonCard, in repository: any CardRepository) async throws -> [PokemonCard] {
        switch card.cardType {
        case .trainer, .energy:
            let ids = lookupIDs(for: card)
            let matches: [PokemonCard]
            if ids.count == 1 {
                matches = try await repository.cards(matchingDeckLimitID: card.identity.deckLimitID, language: card.language)
            } else {
                matches = try await repository.cards(variantIDs: [], deckLimitIDs: ids, functionalCardIDs: [])
            }
            return matches.filter {
                $0.language == card.language && $0.cardType == card.cardType
                    && ids.contains($0.identity.deckLimitID)
                    && (card.cardType != .energy || $0.energyDetails?.kind == card.energyDetails?.kind)
            }
        default:
            let matches = try await repository.cards(matchingName: card.name, language: card.language)
            return matches.filter {
                $0.language == card.language && $0.name == card.name && $0.setCode == card.setCode
                    && $0.identity.functionalCardID == card.identity.functionalCardID
            }
        }
    }

    private func lookupIDs(for card: PokemonCard) -> Set<String> {
        let id = card.identity.deckLimitID
        if card.cardType == .trainer {
            if Self.bossOrdersIDs.contains(id) { return Self.bossOrdersIDs }
            if Self.professorsResearchIDs.contains(id) { return Self.professorsResearchIDs }
        }
        let energyPrefix = "decklimit_energy_"
        if card.energyDetails?.kind == .basic, id.hasPrefix(energyPrefix) {
            let name = id.dropFirst(energyPrefix.count)
            let basicPrefix = "basic-"
            let plain = name.hasPrefix(basicPrefix) ? name.dropFirst(basicPrefix.count) : name
            return [energyPrefix + plain, energyPrefix + basicPrefix + plain]
        }
        return [id]
    }

    // Some historical TCGdex entries include the printed character subtitle in their English
    // canonical name. These aliases are for browsing; do not rewrite stored deck or ownership IDs.
    private static let bossOrdersIDs: Set<String> = [
        "decklimit_trainer_boss's-orders", "decklimit_trainer_boss's-orders-(giovanni)",
        "decklimit_trainer_boss's-orders-(lysandre)"
    ]

    private static let professorsResearchIDs: Set<String> = [
        "decklimit_trainer_professor's-research", "decklimit_trainer_professor's-research-(professor-oak)",
        "decklimit_trainer_professor's-research-(professor-magnolia)",
        "decklimit_trainer_professor's-research-(professor-juniper)"
    ]
}
