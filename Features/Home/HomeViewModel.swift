import Foundation
import Observation
import PokeTrainerLabDomain
import PokeTrainerLabData

@Observable
@MainActor
final class HomeViewModel {
    // MARK: - Database overview
    private(set) var currentLanguage: String = ""
    private(set) var seriesCount: Int = 0
    private(set) var setsCount: Int = 0
    private(set) var cardsCount: Int = 0
    private(set) var cardsByLanguage: [(String, Int)] = []
    private(set) var cardsByProvider: [(String, Int)] = []

    // MARK: - Set coverage
    private(set) var setsWithLogoCount: Int = 0
    private(set) var setsWithSymbolCount: Int = 0
    private(set) var setsWithZeroCardsCount: Int = 0
    private(set) var setsWithCountMismatchCount: Int = 0
    private(set) var diagnosticSetRows: [AppDatabase.DiagnosticSetRow] = []

    // MARK: - Identity & dedup
    private(set) var variantCardsCount: Int = 0
    private(set) var functionalCardsCount: Int = 0
    private(set) var deckLimitGroupsCount: Int = 0
    private(set) var localizedNameGroupsCount: Int = 0
    private(set) var sampleCardName: String?

    // MARK: - Type / sub-tag breakdown
    private(set) var pokemonCount: Int = 0
    private(set) var trainerCount: Int = 0
    private(set) var energyCount: Int = 0
    private(set) var unknownTypeCount: Int = 0
    private(set) var cardsWithAbilitiesCount: Int = 0
    private(set) var highDamageCardsCount: Int = 0
    private(set) var aceSpecCount: Int = 0
    private(set) var pokemonExCount: Int = 0
    private(set) var megaPokemonExCount: Int = 0

    // MARK: - Energy breakdown
    private(set) var basicEnergyCount: Int = 0
    private(set) var specialEnergyCount: Int = 0
    private(set) var unknownEnergyCount: Int = 0

    // MARK: - Assets
    private(set) var cardsWithFrontImageCount: Int = 0
    private(set) var cardsWithoutFrontImageCount: Int = 0
    private(set) var cardsWithFoilImageCount: Int = 0
    private(set) var cardsWithMissingRegulationMarkCount: Int = 0

    private(set) var errorMessage: String?
    private(set) var isLoading = false

    private let cardRepository: CardRepository
    private let database: AppDatabase
    private let userProfileRepository: any UserProfileRepository
    private let filterCardsUseCase: FilterCardsUseCase
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase

    init(
        cardRepository: CardRepository,
        database: AppDatabase,
        userProfileRepository: any UserProfileRepository,
        filterCardsUseCase: FilterCardsUseCase = FilterCardsUseCase(),
        buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase = BuildCardSearchIndexUseCase()
    ) {
        self.cardRepository = cardRepository
        self.database = database
        self.userProfileRepository = userProfileRepository
        self.filterCardsUseCase = filterCardsUseCase
        self.buildCardSearchIndexUseCase = buildCardSearchIndexUseCase
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        let language = userProfileRepository.load().cardLanguage
        currentLanguage = language.identifier

        do {
            async let cardsTask = cardRepository.cards()
            async let cardsByLanguageTask = database.cardCountByLanguage()
            async let cardsByProviderTask = database.cardCountByProvider(language: language.identifier)
            async let seriesCountTask = database.seriesCount()
            async let setsCountTask = database.setsCount(language: language.identifier)
            async let diagnosticRowsTask = database.diagnosticSetRows(language: language.identifier)

            let cards = try await cardsTask
            let byLanguage = try await cardsByLanguageTask
            let byProvider = try await cardsByProviderTask
            seriesCount = try await seriesCountTask
            setsCount = try await setsCountTask
            diagnosticSetRows = try await diagnosticRowsTask

            cardsByLanguage = byLanguage.sorted { $0.key < $1.key }
            cardsByProvider = byProvider.sorted { $0.key < $1.key }

            applyCardStats(cards: cards)
            applySetCoverage(rows: diagnosticSetRows)

            errorMessage = nil
        } catch {
            errorMessage = String(describing: error)
        }
    }

    private func applyCardStats(cards: [PokemonCard]) {
        let index = buildCardSearchIndexUseCase.execute(cards: cards)

        cardsCount = cards.count
        variantCardsCount = Set(cards.map(\.identity.variantID)).count
        functionalCardsCount = Set(cards.map(\.identity.functionalCardID)).count
        deckLimitGroupsCount = Set(cards.map(\.identity.deckLimitID)).count
        localizedNameGroupsCount = Set(cards.map(\.identity.localizedNameKey)).count
        sampleCardName = cards.first?.name

        pokemonCount = count(cards: cards, index: index, filter: CardFilter(cardTypes: [.pokemon]))
        trainerCount = count(cards: cards, index: index, filter: CardFilter(cardTypes: [.trainer]))
        energyCount = count(cards: cards, index: index, filter: CardFilter(cardTypes: [.energy]))
        unknownTypeCount = cards.filter { $0.cardType == .unknown }.count

        cardsWithAbilitiesCount = count(cards: cards, index: index, filter: CardFilter(tags: [.hasAbility]))
        highDamageCardsCount = count(cards: cards, index: index, filter: CardFilter(tags: [.highDamage]))
        aceSpecCount = count(cards: cards, index: index, filter: CardFilter(tags: [.aceSpec]))
        pokemonExCount = count(cards: cards, index: index, filter: CardFilter(tags: [.pokemonEx]))
        megaPokemonExCount = count(cards: cards, index: index, filter: CardFilter(tags: [.megaPokemonEx]))

        basicEnergyCount = cards.filter { $0.energyDetails?.kind == .basic }.count
        specialEnergyCount = cards.filter { $0.energyDetails?.kind == .special }.count
        unknownEnergyCount = cards.filter { $0.energyDetails?.kind == .unknown }.count

        cardsWithFrontImageCount = cards.filter { $0.images.front != nil }.count
        cardsWithoutFrontImageCount = cards.count - cardsWithFrontImageCount
        cardsWithFoilImageCount = cards.filter { $0.images.foil != nil }.count
        cardsWithMissingRegulationMarkCount = cards.filter {
            $0.cardType != .energy && ($0.regulationMark?.isEmpty ?? true)
        }.count
    }

    private func applySetCoverage(rows: [AppDatabase.DiagnosticSetRow]) {
        setsWithLogoCount = rows.filter(\.hasLogo).count
        setsWithSymbolCount = rows.filter(\.hasSymbol).count
        setsWithZeroCardsCount = rows.filter { $0.actualCount == 0 }.count
        setsWithCountMismatchCount = rows.filter {
            $0.expectedCount > 0 && $0.actualCount != $0.expectedCount
        }.count
    }

    private func count(
        cards: [PokemonCard],
        index: [PokemonCard.ID: CardSearchIndex],
        filter: CardFilter
    ) -> Int {
        filterCardsUseCase.execute(cards: cards, index: index, filter: filter).count
    }
}
