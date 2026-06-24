import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class RepositoryTests: XCTestCase {

    private let english = CardLanguage.english
    private let italian = CardLanguage(identifier: "it-IT")

    private func makeDatabase() throws -> AppDatabase { try AppDatabase.inMemory() }

    private func makeCard(
        baseID: String,
        name: String,
        setCode: String = "sv10",
        setAbbreviation: String = "DRI",
        language: CardLanguage,
        deckLimitID: String? = nil
    ) -> PokemonCard {
        let canonical = TCGDexMapper.normalizeCanonical(name)
        let identity = CardIdentity(
            variantID: "\(baseID)_\(language.identifier)",
            functionalCardID: "func_\(canonical)",
            deckLimitID: deckLimitID ?? "decklimit_pokemon_\(canonical)",
            localizedNameKey: "loc_pokemon_\(canonical)"
        )
        return PokemonCard(
            id: identity.variantID,
            identity: identity,
            name: name,
            cardType: .pokemon,
            language: language,
            setCode: setCode,
            setAbbreviation: setAbbreviation,
            regulationMark: "G",
            collectorNumber: CollectorNumber(full: "001/200", numerator: "001", denominator: "200", numeric: 1),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil),
            pokemonDetails: PokemonDetails(hp: 60, retreatCost: 1)
        )
    }

    private func makeSet(code: String = "sv10", language: CardLanguage) -> CardSet {
        CardSet(
            id: "\(code)_\(language.identifier)",
            code: code,
            name: "Test \(language.identifier)",
            abbreviation: "DRI",
            language: language,
            recordsCount: 100,
            resourcePath: "",
            hash: "h",
            seriesID: "sv",
            sortOrder: 0
        )
    }

    // MARK: - Card persistence

    func test_card_upsertAndFetchRoundTrip() async throws {
        let database = try makeDatabase()
        let card = makeCard(baseID: "sv10-001", name: "Bulbasaur", language: english)
        let repo = database.cardRepository as! GRDBCardRepository
        try await repo.upsert([card])
        let stored = try await repo.cards()
        XCTAssertEqual(stored.count, 1)
        let fetched = try await repo.card(id: card.id)
        XCTAssertEqual(fetched.name, "Bulbasaur")
        XCTAssertEqual(fetched.identity.deckLimitID, "decklimit_pokemon_bulbasaur")
    }

    func test_card_separateRowsPerLanguage_andCommonDeckLimit() async throws {
        let database = try makeDatabase()
        let repo = database.cardRepository as! GRDBCardRepository
        let englishCard = makeCard(baseID: "sv10-001", name: "Bulbasaur", language: english)
        let italianCard = makeCard(baseID: "sv10-001", name: "Bulbasaur", language: italian)
        try await repo.upsert([englishCard, italianCard])
        let all = try await repo.cards()
        XCTAssertEqual(all.count, 2)
        let matching = try await repo.cards(matchingDeckLimitID: englishCard.identity.deckLimitID, language: italian)
        XCTAssertEqual(matching.count, 1)
        XCTAssertEqual(matching.first?.language, italian)
    }

    func test_card_bySet_filtersByLanguage() async throws {
        let database = try makeDatabase()
        let cardRepo = database.cardRepository as! GRDBCardRepository
        let englishSet = makeSet(language: english)
        let englishCard = makeCard(baseID: "sv10-001", name: "Pikachu", language: english)
        let italianCard = makeCard(baseID: "sv10-001", name: "Pikachu", language: italian)
        try await cardRepo.upsert([englishCard, italianCard])

        let englishMatch = try await cardRepo.cards(set: englishSet)
        XCTAssertEqual(englishMatch.count, 1)
        XCTAssertEqual(englishMatch.first?.language, english)
    }

    // MARK: - Set persistence

    func test_set_upsertAndFetchBySeries() async throws {
        let database = try makeDatabase()
        let setRepo = database.cardSetRepository as! GRDBCardSetRepository
        try await database.seriesRepository.upsert([Series(id: "sv", name: "Scarlet & Violet", numberOfSet: 20, sortOrder: 0)])
        try await setRepo.upsert([makeSet(language: english), makeSet(code: "sv9", language: english)])
        let grouped = try await setRepo.setsBySeries(language: english)
        XCTAssertEqual(grouped.count, 1)
        XCTAssertEqual(grouped.first?.1.count, 2)
    }

    // MARK: - Ownership

    func test_ownership_upsertAndFetch() async throws {
        let database = try makeDatabase()
        try await database.cardOwnershipRepository.save(
            CardOwnership(variantID: "sv10-001_en-US", copiesCount: 3)
        )
        let stored = try await database.cardOwnershipRepository.ownership(for: "sv10-001_en-US")
        XCTAssertEqual(stored?.copiesCount, 3)
        XCTAssertTrue(stored?.isOwned == true)
    }

    func test_ownership_perLanguageStoredIndependently() async throws {
        let database = try makeDatabase()
        let repo = database.cardOwnershipRepository
        try await repo.save(CardOwnership(variantID: "sv10-001_en-US", copiesCount: 2))
        try await repo.save(CardOwnership(variantID: "sv10-001_it-IT", copiesCount: 1))
        let all = try await repo.ownerships()
        XCTAssertEqual(all.count, 2)
    }

    func test_eraseAllRows_clearsEverything() async throws {
        let database = try makeDatabase()
        let cardRepo = database.cardRepository as! GRDBCardRepository
        try await cardRepo.upsert([makeCard(baseID: "x-1", name: "A", language: english)])
        try await database.eraseAllRows()
        let count = try await cardRepo.cardCount()
        XCTAssertEqual(count, 0)
    }
}
