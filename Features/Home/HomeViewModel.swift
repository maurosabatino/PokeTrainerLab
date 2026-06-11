import Foundation

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var cardsCount: Int = 0
    @Published private(set) var variantCardsCount: Int = 0
    @Published private(set) var functionalCardsCount: Int = 0
    @Published private(set) var deckLimitGroupsCount: Int = 0
    @Published private(set) var localizedNameGroupsCount: Int = 0
    @Published private(set) var sampleCardName: String?
    @Published private(set) var pokemonCount: Int = 0
    @Published private(set) var trainerCount: Int = 0
    @Published private(set) var cardsWithAbilitiesCount: Int = 0
    @Published private(set) var highDamageCardsCount: Int = 0
    @Published private(set) var aceSpecCount: Int = 0
    @Published private(set) var pokemonExCount: Int = 0
    @Published private(set) var megaPokemonExCount: Int = 0
    @Published private(set) var errorMessage: String?
    @Published private(set) var basicEnergyCount: Int = 0
    @Published private(set) var specialEnergyCount: Int = 0
    @Published private(set) var unknownEnergyCount: Int = 0

    private let cardRepository: CardRepository
    private let filterCardsUseCase: FilterCardsUseCase

    init(
        cardRepository: CardRepository,
        filterCardsUseCase: FilterCardsUseCase = FilterCardsUseCase()
    ) {
        self.cardRepository = cardRepository
        self.filterCardsUseCase = filterCardsUseCase
    }

    func load() async {
        do {
            let cards = try await cardRepository.cards()

            cardsCount = cards.count
            variantCardsCount = Set(cards.map(\.identity.variantID)).count
            functionalCardsCount = Set(cards.map(\.identity.functionalCardID)).count
            deckLimitGroupsCount = Set(cards.map(\.identity.deckLimitID)).count
            localizedNameGroupsCount = Set(cards.map(\.identity.localizedNameKey)).count
            sampleCardName = cards.first?.name

            pokemonCount = count(
                cards: cards,
                filter: CardFilter(cardTypes: [.pokemon])
            )

            trainerCount = count(
                cards: cards,
                filter: CardFilter(cardTypes: [.trainer])
            )

            cardsWithAbilitiesCount = count(
                cards: cards,
                filter: CardFilter(tags: [.hasAbility])
            )

            highDamageCardsCount = count(
                cards: cards,
                filter: CardFilter(tags: [.highDamage])
            )

            aceSpecCount = count(
                cards: cards,
                filter: CardFilter(tags: [.aceSpec])
            )

            pokemonExCount = count(
                cards: cards,
                filter: CardFilter(tags: [.pokemonEx])
            )

            megaPokemonExCount = count(
                cards: cards,
                filter: CardFilter(tags: [.megaPokemonEx])
            )

            basicEnergyCount = cards.filter { $0.energyDetails?.kind == .basic }.count
            specialEnergyCount = cards.filter { $0.energyDetails?.kind == .special }.count
            unknownEnergyCount = cards.filter { $0.energyDetails?.kind == .unknown }.count

            errorMessage = nil
        } catch {
            cardsCount = 0
            variantCardsCount = 0
            functionalCardsCount = 0
            deckLimitGroupsCount = 0
            localizedNameGroupsCount = 0
            sampleCardName = nil
            pokemonCount = 0
            trainerCount = 0
            cardsWithAbilitiesCount = 0
            highDamageCardsCount = 0
            aceSpecCount = 0
            pokemonExCount = 0
            megaPokemonExCount = 0
            basicEnergyCount = 0
            specialEnergyCount = 0
            unknownEnergyCount = 0
            errorMessage = String(describing: error)
        }
    }

    private func count(
        cards: [PokemonCard],
        filter: CardFilter
    ) -> Int {
        filterCardsUseCase.execute(
            cards: cards,
            filter: filter
        )
        .count
    }
}
