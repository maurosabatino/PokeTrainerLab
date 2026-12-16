import PokeTrainerLabData
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class HomeViewModelTests: XCTestCase {
    func test_activeDeckValidation_usesCompetitiveFormatFromProfile() async throws {
        let catalog = [Self.basicEnergy, Self.rotatedPokemon]
        let deck = Deck(name: "Test", cards: [
            DeckCard(
                variantID: Self.basicEnergy.id,
                functionalCardID: "basic-energy",
                deckLimitID: "basic-energy",
                section: .energy,
                quantity: 56
            ),
            DeckCard(
                variantID: Self.rotatedPokemon.id,
                functionalCardID: "rotated-pokemon",
                deckLimitID: "rotated-pokemon",
                section: .pokemon,
                quantity: 4
            )
        ])

        let standardModel = try makeViewModel(catalog: catalog, decks: [deck], format: .standard)
        await standardModel.load()
        XCTAssertEqual(standardModel.activeDeckValidationFormat, .standard)
        XCTAssertFalse(standardModel.isActiveDeckValid)
        XCTAssertTrue(standardModel.activeDeckValidationIssues.contains {
            if case .illegalInFormat = $0 { return true }
            return false
        })

        let expandedModel = try makeViewModel(catalog: catalog, decks: [deck], format: .expanded)
        await expandedModel.load()
        XCTAssertEqual(expandedModel.activeDeckValidationFormat, .expanded)
        XCTAssertTrue(expandedModel.activeDeckValidationIssues.isEmpty)
        XCTAssertTrue(expandedModel.isActiveDeckValid)
    }

    func test_noDeck_hasNoValidationIssuesAndIsNotValid() async throws {
        let model = try makeViewModel(catalog: [Self.basicEnergy], decks: [], format: .standard)
        await model.load()
        XCTAssertNil(model.activeDeck)
        XCTAssertTrue(model.activeDeckValidationIssues.isEmpty)
        XCTAssertFalse(model.isActiveDeckValid)
    }

    private func makeViewModel(
        catalog: [PokemonCard],
        decks: [Deck],
        format: DeckFormat
    ) throws -> HomeViewModel {
        HomeViewModel(
            cardRepository: StubCardRepository(catalog: catalog),
            cardSetRepository: StubHomeCardSetRepository(),
            cardOwnershipRepository: StubCardOwnershipRepository(),
            deckRepository: StubDeckRepository(decks: decks),
            dashboardData: HomeDashboardDataAdapter(database: try AppDatabase.inMemory()),
            userProfileRepository: StubUserProfileRepository(
                profile: UserProfile(cardLanguage: .appDefault, appLanguage: "it", competitiveFormat: format)
            )
        )
    }

    private static let basicEnergy = PokemonCard(
        id: "energy-001_it-IT",
        identity: CardIdentity(
            variantID: "energy-001_it-IT", functionalCardID: "basic-energy", deckLimitID: "basic-energy",
            localizedNameKey: "basic-energy", archetypeID: "basic-energy"
        ),
        name: "Energia Base", cardType: .energy, language: .appDefault, setCode: "energy",
        collectorNumber: CollectorNumber(full: "001", numerator: "001", denominator: "", numeric: 1),
        sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil),
        energyDetails: EnergyDetails(kind: .basic)
    )

    private static let rotatedPokemon = PokemonCard(
        id: "sv01-001_it-IT",
        identity: CardIdentity(
            variantID: "sv01-001_it-IT", functionalCardID: "rotated-pokemon", deckLimitID: "rotated-pokemon",
            localizedNameKey: "rotated-pokemon", archetypeID: "rotated-pokemon"
        ),
        name: "Rotatedmon", cardType: .pokemon, language: .appDefault, setCode: "sv01",
        regulationMark: "G",
        collectorNumber: CollectorNumber(full: "001", numerator: "001", denominator: "", numeric: 1),
        sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil)
    )
}

private enum StubError: Error {
    case notFound
}

private struct StubCardRepository: CardRepository {
    let catalog: [PokemonCard]

    func cards() async throws -> [PokemonCard] { catalog }
    func cards(set _: CardSet) async throws -> [PokemonCard] { catalog }
    func card(id: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard {
        guard let card = catalog.first(where: { $0.id == id }) else { throw StubError.notFound }
        return card
    }

    func cards(matchingDeckLimitID deckLimitID: String, language _: CardLanguage) async throws -> [PokemonCard] {
        catalog.filter { $0.identity.deckLimitID == deckLimitID }
    }
    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] { catalog }
    func cards(setAbbreviation _: String, collectorNumber _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        catalog
    }
}

private struct StubHomeCardSetRepository: CardSetRepository {
    func sets(language _: CardLanguage) async throws -> [CardSet] { [] }
    func setsBySeries(language _: CardLanguage) async throws -> [(Series, [CardSet])] { [] }
}

private struct StubCardOwnershipRepository: CardOwnershipRepository {
    func ownerships() async throws -> [CardOwnership] { [] }
    func ownership(for _: String) async throws -> CardOwnership? { nil }
    func save(_: CardOwnership) async throws {}
    func deleteOwnership(for _: String) async throws {}
}

private struct StubDeckRepository: DeckRepository {
    let decks: [Deck]

    func decks() async throws -> [Deck] { decks }
    func deck(id: Deck.ID) async throws -> Deck? { decks.first { $0.id == id } }
    func save(_: Deck) async throws {}
    func delete(id _: Deck.ID) async throws {}
}

private struct StubUserProfileRepository: UserProfileRepository {
    let profile: UserProfile

    func load() -> UserProfile { profile }
    func save(_: UserProfile) {}
}
