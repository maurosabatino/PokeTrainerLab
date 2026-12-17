import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class CardScannerViewModelTests: XCTestCase {

    func test_prepare_unsupportedDeviceFallsBackToManual() async {
        let viewModel = makeViewModel(availability: .unsupported)
        await viewModel.prepare()
        XCTAssertEqual(viewModel.phase, .unavailable)
        XCTAssertTrue(viewModel.showsManualFallback)
    }

    func test_prepare_deniedPermissionFallsBackToManual() async {
        let viewModel = makeViewModel(availability: .permissionDenied)
        await viewModel.prepare()
        XCTAssertEqual(viewModel.phase, .permissionDenied)
        XCTAssertTrue(viewModel.showsManualFallback)
    }

    func test_recognition_needsStableSightingBeforeConfirmation() async {
        let viewModel = makeViewModel(availability: .available)
        await viewModel.prepare()
        await viewModel.handleRecognizedLines(["Charizard ex", "OBF 125/197"])
        XCTAssertEqual(viewModel.phase, .scanning)
        XCTAssertEqual(viewModel.candidateMatches.first?.card.id, "obf-125")
        await viewModel.handleRecognizedLines(["Charizard ex", "OBF 125/197"])
        XCTAssertEqual(viewModel.phase, .confirming)
        XCTAssertEqual(viewModel.selectedMatch?.card.id, "obf-125")
    }

    func test_recognition_neverAddsAutomatically() async {
        let ownership = ScannerOwnershipRepository()
        let viewModel = makeViewModel(availability: .available, ownershipRepository: ownership)
        await viewModel.prepare()
        await viewModel.handleRecognizedLines(["OBF 125/197"], force: true)
        XCTAssertEqual(viewModel.phase, .confirming)
        let savedBeforeConfirmation = await ownership.savedCount
        XCTAssertEqual(savedBeforeConfirmation, 0)
        await viewModel.addSelectedToCollection()
        let savedAfterConfirmation = await ownership.savedCount
        XCTAssertEqual(savedAfterConfirmation, 1)
        XCTAssertNotNil(viewModel.successMessage)
    }

    func test_manualSearch_byPrintedCodeAndByName() async {
        let viewModel = makeViewModel(availability: .unsupported)
        await viewModel.prepare()
        viewModel.manualText = "OBF 125/197"
        await viewModel.searchManually()
        XCTAssertEqual(viewModel.manualMatches.first?.card.id, "obf-125")
        viewModel.manualText = "chariz"
        await viewModel.searchManually()
        XCTAssertEqual(viewModel.manualMatches.first?.card.id, "obf-125")
        if let match = viewModel.manualMatches.first {
            await viewModel.selectManualMatch(match)
        }
        XCTAssertEqual(viewModel.phase, .confirming)
    }

    func test_addSelectedToDeck_respectsCopyLimitMessage() async {
        let deckRepository = ScannerDeckRepository(decks: [Deck(name: "Test")])
        let viewModel = makeViewModel(availability: .available, deckRepository: deckRepository)
        await viewModel.prepare()
        await viewModel.handleRecognizedLines(["OBF 125/197"], force: true)
        guard let deck = viewModel.decks.first else {
            XCTFail("Expected the deck to be loaded for confirmation")
            return
        }
        await viewModel.addSelectedToDeck(deck)
        XCTAssertNotNil(viewModel.successMessage)
        let savedDecks = await deckRepository.savedDecks
        XCTAssertEqual(savedDecks.first?.cards.first?.quantity, 1)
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
