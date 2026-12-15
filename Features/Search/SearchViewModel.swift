import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class SearchViewModel {
    var searchText = ""

    var selectedCardType: CardType?

    var selectedTags: Set<CompetitiveTag> = []

    private(set) var results: [PokemonCard] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    var hasActiveFilters: Bool {
        selectedCardType != nil || !selectedTags.isEmpty
    }

    var activeFiltersCount: Int {
        (selectedCardType != nil ? 1 : 0) + selectedTags.count
    }

    var isSearchActive: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasActiveFilters
    }

    private var allCards: [PokemonCard] = []
    private var searchIndex: [PokemonCard.ID: CardSearchIndex] = [:]

    private let cardRepository: CardRepository
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase = BuildCardSearchIndexUseCase(),
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.buildCardSearchIndexUseCase = buildCardSearchIndexUseCase
        self.logger = logger
    }

    func load() async {
        guard allCards.isEmpty else {
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            let cards = try await cardRepository.cards()
            let useCase = buildCardSearchIndexUseCase
            // Must escape @MainActor to build the index on a background thread.
            // A plain Task {} would inherit MainActor isolation and block the UI.
            let index = await Task.detached(priority: .utility) {
                useCase.execute(cards: cards)
            }.value
            allCards = cards
            searchIndex = index
            await updateResults(debounce: false)
        } catch {
            logger?.error("Failed loading search catalog: \(error)")
            errorMessage = "Non riesco a caricare le carte. Riprova tra poco."
        }

        isLoading = false
    }

    func selectCardType(_ type: CardType?) {
        selectedCardType = type
    }

    func toggleTag(_ tag: CompetitiveTag) {
        if selectedTags.contains(tag) {
            selectedTags.remove(tag)
        } else {
            selectedTags.insert(tag)
        }
    }

    func resetFilters() {
        selectedCardType = nil
        selectedTags = []
    }

    struct Criteria: Hashable {
        let text: String
        let type: CardType?
        let tags: Set<CompetitiveTag>
    }

    var criteria: Criteria {
        Criteria(text: searchText, type: selectedCardType, tags: selectedTags)
    }

    func updateResults(debounce: Bool = true) async {
        guard isSearchActive else {
            results = []
            return
        }

        let request = criteria
        if debounce {
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        }
        let query = request.text.normalizedForSearch
        let cards = allCards
        let indexByID = searchIndex
        let filtered = await Task.detached(priority: .userInitiated) {
            cards.filter { card in
                guard let index = indexByID[card.id] else {
                    return false
                }

                if !query.isEmpty, !index.normalizedText.contains(query) {
                    return false
                }

                if let cardType = request.type, card.cardType != cardType {
                    return false
                }

                if !request.tags.isEmpty, !request.tags.isSubset(of: index.tags) {
                    return false
                }

                return true
            }
        }.value
        guard !Task.isCancelled, criteria == request else { return }
        results = filtered
    }
}
