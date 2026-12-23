import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

@MainActor
@Suite(.serialized)
final class CardScannerViewModelTests {
    @Test
    func test_prepare_unsupportedDeviceFallsBackToManual() async {
        let viewModel = makeViewModel(availability: .unsupported)
        await viewModel.prepare()
        #expect((viewModel.phase) == .unavailable)
        #expect(viewModel.showsManualFallback)
    }

    @Test
    func test_prepare_deniedPermissionFallsBackToManual() async {
        let viewModel = makeViewModel(availability: .permissionDenied)
        await viewModel.prepare()
        #expect((viewModel.phase) == .permissionDenied)
        #expect(viewModel.showsManualFallback)
    }

    @Test
    func test_recognition_needsStableSightingBeforeConfirmation() async {
        let viewModel = makeViewModel(availability: .available)
        await viewModel.prepare()
        await viewModel.handleRecognizedLines(["Charizard ex", "OBF 125/197"])
        #expect((viewModel.phase) == .scanning)
        #expect((viewModel.candidateMatches.first?.card.id) == "obf-125")
        await viewModel.handleRecognizedLines(["Charizard ex", "OBF 125/197"])
        #expect((viewModel.phase) == .confirming)
        #expect((viewModel.selectedMatch?.card.id) == "obf-125")
    }

    @Test
    func test_recognition_neverAddsAutomatically() async {
        let ownership = ScannerOwnershipRepository()
        let viewModel = makeViewModel(availability: .available, ownershipRepository: ownership)
        await viewModel.prepare()
        await viewModel.handleRecognizedLines(["OBF 125/197"], force: true)
        #expect((viewModel.phase) == .confirming)
        let savedBeforeConfirmation = await ownership.savedCount
        #expect(savedBeforeConfirmation == 0)
        await viewModel.addSelectedToCollection()
        let savedAfterConfirmation = await ownership.savedCount
        #expect(savedAfterConfirmation == 1)
        #expect((viewModel.successMessage) != nil)
    }

    @Test
    func test_manualSearch_byPrintedCodeAndByName() async {
        let viewModel = makeViewModel(availability: .unsupported)
        await viewModel.prepare()
        viewModel.manualText = "OBF 125/197"
        await viewModel.searchManually()
        #expect((viewModel.manualMatches.first?.card.id) == "obf-125")
        viewModel.manualText = "chariz"
        await viewModel.searchManually()
        #expect((viewModel.manualMatches.first?.card.id) == "obf-125")
        if let match = viewModel.manualMatches.first {
            await viewModel.selectManualMatch(match)
        }
        #expect((viewModel.phase) == .confirming)
    }

    @Test
    func test_addSelectedToDeck_respectsCopyLimitMessage() async {
        let deckRepository = ScannerDeckRepository(decks: [Deck(name: "Test")])
        let viewModel = makeViewModel(availability: .available, deckRepository: deckRepository)
        await viewModel.prepare()
        await viewModel.handleRecognizedLines(["OBF 125/197"], force: true)
        guard let deck = viewModel.decks.first else {
            Issue.record(Comment(rawValue: "Expected the deck to be loaded for confirmation"))
            return
        }
        await viewModel.addSelectedToDeck(deck)
        #expect((viewModel.successMessage) != nil)
        let savedDecks = await deckRepository.savedDecks
        #expect((savedDecks.first?.cards.first?.quantity) == 1)
    }

    private func makeViewModel(
        availability: CardScannerAvailability,
        ownershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil
    ) -> CardScannerViewModel {
        CardScannerViewModel(
            cardRepository: ScannerCardRepository(),
            cardOwnershipRepository: ownershipRepository,
            deckRepository: deckRepository,
            availabilityProvider: StubAvailabilityProvider(stubbed: availability)
        )
    }
}

private struct StubAvailabilityProvider: CardScannerAvailabilityProviding {
    let stubbed: CardScannerAvailability
    func availability() -> CardScannerAvailability { stubbed }
    func requestPermission() async -> Bool { stubbed == .available }
}

private struct ScannerCardRepository: CardRepository {
    private var sample: PokemonCard {
        PokemonCard(
            id: "obf-125",
            identity: CardIdentity(
                variantID: "obf-125", functionalCardID: "charizard-ex",
                deckLimitID: "charizard-ex", localizedNameKey: "charizard-ex"
            ),
            name: "Charizard ex", cardType: .pokemon, language: .english,
            setCode: "sv03", setAbbreviation: "OBF",
            collectorNumber: CollectorNumber(full: "125/197", numerator: "125", denominator: "197", numeric: 125),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil)
        )
    }

    func cards() async throws -> [PokemonCard] { [sample] }
    func cards(set _: CardSet) async throws -> [PokemonCard] { [sample] }
    func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard { sample }
    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] { [sample] }
    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] { [sample] }
    func cards(
        setAbbreviation _: String,
        collectorNumber _: String,
        language _: CardLanguage
    ) async throws -> [PokemonCard] { [sample] }
}

private actor ScannerOwnershipRepository: CardOwnershipRepository {
    private(set) var savedCount = 0
    private var storage: [String: CardOwnership] = [:]

    func ownerships() async throws -> [CardOwnership] { Array(storage.values) }
    func ownership(for variantID: String) async throws -> CardOwnership? { storage[variantID] }
    func save(_ ownership: CardOwnership) async throws {
        storage[ownership.variantID] = ownership
        savedCount += 1
    }
    func deleteOwnership(for variantID: String) async throws { storage[variantID] = nil }
}

private actor ScannerDeckRepository: DeckRepository {
    private(set) var savedDecks: [Deck] = []
    private var storage: [Deck]

    init(decks: [Deck]) { storage = decks }

    func decks() async throws -> [Deck] { storage }
    func deck(id: Deck.ID) async throws -> Deck? { storage.first { $0.id == id } }
    func save(_ deck: Deck) async throws {
        storage = storage.map { $0.id == deck.id ? deck : $0 }
        savedDecks.append(deck)
    }
    func delete(id: Deck.ID) async throws { storage.removeAll { $0.id == id } }
}
