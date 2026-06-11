import Foundation

@MainActor
final class CardDetailViewModel: ObservableObject {
    @Published private(set) var card: PokemonCard?
    @Published private(set) var variants: [PokemonCard] = []
    @Published private(set) var ownershipsByVariantID: [String: CardOwnership] = [:]
    @Published private(set) var isLoading = false
    @Published private(set) var isUpdatingOwnership = false
    @Published private(set) var errorMessage: String?

    private let cardID: PokemonCard.ID
    private let knownVariants: [PokemonCard]
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase
    private let updateCardOwnershipUseCase: UpdateCardOwnershipUseCase
    private let logger: AppLogger?

    init(
        cardID: PokemonCard.ID,
        variants: [PokemonCard] = [],
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase = BuildExpansionOwnershipSummaryUseCase(),
        updateCardOwnershipUseCase: UpdateCardOwnershipUseCase = UpdateCardOwnershipUseCase(),
        logger: AppLogger? = nil
    ) {
        self.cardID = cardID
        knownVariants = variants
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.buildExpansionOwnershipSummaryUseCase = buildExpansionOwnershipSummaryUseCase
        self.updateCardOwnershipUseCase = updateCardOwnershipUseCase
        self.logger = logger
    }

    func load() async {
        isLoading = true
        errorMessage = nil

        do {
            let loadedCard = try await cardRepository.card(
                id: cardID
            )

            card = loadedCard
            variants = sortedVariants(
                knownVariants.isEmpty ? [loadedCard] : knownVariants
            )

            if let cardOwnershipRepository {
                let ownerships = try await cardOwnershipRepository.ownerships()

                ownershipsByVariantID = Dictionary(
                    uniqueKeysWithValues: ownerships.map { ownership in
                        (
                            ownership.variantID,
                            ownership
                        )
                    }
                )
            }
        } catch {
            logger?.error("Failed loading card detail \(cardID): \(error)")
            card = nil
            variants = []
            ownershipsByVariantID = [:]
            errorMessage = "Non riesco a caricare questa carta. Riprova tra poco."
        }

        isLoading = false
    }

    func incrementOwnership(for variant: PokemonCard) async {
        await updateOwnership(
            for: variant,
            operation: .increment
        )
    }

    func decrementOwnership(for variant: PokemonCard) async {
        await updateOwnership(
            for: variant,
            operation: .decrement
        )
    }

    func copiesCount(for variant: PokemonCard) -> Int {
        ownershipsByVariantID[variant.identity.variantID]?.copiesCount ?? 0
    }

    func ownership(for variant: PokemonCard) -> CardOwnership? {
        ownershipsByVariantID[variant.identity.variantID]
    }

    func variantTitle(for variant: PokemonCard) -> String {
        guard variants.count > 1 else {
            return "Regular"
        }

        if variant.foil?.isReverse == true {
            return "Reverse"
        }

        return "Regular"
    }

    private func updateOwnership(
        for variant: PokemonCard,
        operation: OwnershipUpdateOperation
    ) async {
        guard let cardOwnershipRepository else {
            return
        }

        isUpdatingOwnership = true
        errorMessage = nil

        do {
            let updatedOwnership: CardOwnership = switch operation {
            case .increment:
                try await updateCardOwnershipUseCase.increment(
                    variantID: variant.identity.variantID,
                    repository: cardOwnershipRepository
                )

            case .decrement:
                try await updateCardOwnershipUseCase.decrement(
                    variantID: variant.identity.variantID,
                    repository: cardOwnershipRepository
                )
            }

            if updatedOwnership.isOwned {
                ownershipsByVariantID[updatedOwnership.variantID] = updatedOwnership
            } else {
                ownershipsByVariantID.removeValue(
                    forKey: updatedOwnership.variantID
                )
            }
        } catch {
            logger?.error("Failed updating ownership for variant \(variant.identity.variantID): \(error)")
            errorMessage = "Non riesco ad aggiornare la collezione. Riprova tra poco."
        }

        isUpdatingOwnership = false
    }

    private func sortedVariants(_ variants: [PokemonCard]) -> [PokemonCard] {
        variants.sorted { lhs, rhs in
            variantPriority(lhs) < variantPriority(rhs)
        }
    }

    private func variantPriority(_ card: PokemonCard) -> Int {
        if card.foil?.isReverse == true {
            return 1
        }

        return 0
    }
}

private enum OwnershipUpdateOperation {
    case increment
    case decrement
}
