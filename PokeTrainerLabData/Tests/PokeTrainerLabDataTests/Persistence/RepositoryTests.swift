import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class RepositoryTests: XCTestCase {

    private let english = CardLanguage.english
    private let italian = CardLanguage(identifier: "it-IT")

    private func makeDatabase() throws -> AppDatabase { try AppDatabase.inMemory() }

    private struct CardFixture {
        let baseID: String
        let name: String
        var setCode: String = "sv10"
        var setAbbreviation: String = "DRI"
        let language: CardLanguage
        var deckLimitID: String?
        var explicitID: String?
        var collectorNumber = CollectorNumber(full: "001/200", numerator: "001", denominator: "200", numeric: 1)
        var rules: [CardRuleBlock] = []
    }

    private func makeCard(_ fixture: CardFixture) -> PokemonCard {
        let baseID = fixture.baseID
        let name = fixture.name
        let setCode = fixture.setCode
        let setAbbreviation = fixture.setAbbreviation
        let language = fixture.language
        let deckLimitID = fixture.deckLimitID
        let explicitID = fixture.explicitID
        let collectorNumber = fixture.collectorNumber
        let rules = fixture.rules
        let canonical = TCGDexMapper.normalizeCanonical(name)
        let identity = CardIdentity(
            variantID: explicitID ?? "\(baseID)_\(language.identifier)",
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
            collectorNumber: collectorNumber,
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil),
            pokemonDetails: PokemonDetails(hp: 60, retreatCost: 1),
            rules: rules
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
        let card = makeCard(CardFixture(baseID: "sv10-001", name: "Bulbasaur", language: english))
        let repo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        try await repo.upsert([card])
        let stored = try await repo.cards()
        XCTAssertEqual(stored.count, 1)
        let fetched = try await repo.card(id: card.id, language: english)
        XCTAssertEqual(fetched.name, "Bulbasaur")
        XCTAssertEqual(fetched.identity.deckLimitID, "decklimit_pokemon_bulbasaur")
    }

    func test_searchCatalog_keepsGameplayRulesAndObservesCommittedCardChanges() async throws {
        let database = try makeDatabase()
        let repo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let original = makeCard(CardFixture(
            baseID: "sv10-001", name: "Bulbasaur", language: italian,
            rules: [.attack(CardAttack(name: "Spora rarissima", text: "Scarta una carta."))]
        ))
        try await repo.upsert([original])

        async let search = repo.searchCatalog()
        async let deckBuilder = repo.searchCatalog()
        let (searchSnapshot, builderSnapshot) = try await (search, deckBuilder)
        XCTAssertEqual(searchSnapshot.cards, builderSnapshot.cards)
        XCTAssertEqual(searchSnapshot.index, builderSnapshot.index)
        XCTAssertEqual(searchSnapshot.index[original.id]?.matches("spora rarissima"), true)
        XCTAssertEqual(searchSnapshot.index[original.id]?.tags.contains(.disruption), true)

        let changed = makeCard(CardFixture(
            baseID: "sv10-001", name: "Bulbasaur", language: italian,
            rules: [.attack(CardAttack(name: "Nuovo attacco", text: "Pesca 2 carte."))]
        ))
        try await repo.upsert([changed])
        let updated = try await repo.searchCatalog()
        XCTAssertEqual(updated.index[changed.id]?.matches("nuovo attacco"), true)
        XCTAssertEqual(updated.index[changed.id]?.matches("spora rarissima"), false)
        XCTAssertEqual(updated.index[changed.id]?.tags.contains(.drawSupport), true)

        try await database.eraseAllRows()
        let cleared = try await repo.searchCatalog()
        XCTAssertTrue(cleared.cards.isEmpty)
        XCTAssertTrue(cleared.index.isEmpty)
    }

    func test_card_sameIDInTwoLanguages_lookupIsLanguageScoped() async throws {
        let database = try makeDatabase()
        let repo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let englishCard = makeCard(CardFixture(
            baseID: "sv10-001", name: "Bulbasaur", language: english, explicitID: "sv10-001"
        ))
        let italianCard = makeCard(CardFixture(
            baseID: "sv10-001", name: "Bulbasaur IT", language: italian, explicitID: "sv10-001"
        ))
        try await repo.upsert([englishCard, italianCard])

        let fetchedEnglish = try await repo.card(id: "sv10-001", language: english)
        let fetchedItalian = try await repo.card(id: "sv10-001", language: italian)
        XCTAssertEqual(fetchedEnglish.language, english)
        XCTAssertEqual(fetchedEnglish.name, "Bulbasaur")
        XCTAssertEqual(fetchedItalian.language, italian)
        XCTAssertEqual(fetchedItalian.name, "Bulbasaur IT")

        do {
            _ = try await repo.card(id: "sv10-001", language: CardLanguage(identifier: "de-DE"))
            XCTFail("A language without that id must not fall back to another language")
        } catch {
            XCTAssertEqual(error as? CardRepositoryError, .cardNotFound(id: "sv10-001"))
        }
    }

    func test_card_separateRowsPerLanguage_andCommonDeckLimit() async throws {
        let database = try makeDatabase()
        let repo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let englishCard = makeCard(CardFixture(baseID: "sv10-001", name: "Bulbasaur", language: english))
        let italianCard = makeCard(CardFixture(baseID: "sv10-001", name: "Bulbasaur", language: italian))
        try await repo.upsert([englishCard, italianCard])
        let all = try await repo.cards()
        XCTAssertEqual(all.count, 2)
        let matching = try await repo.cards(matchingDeckLimitID: englishCard.identity.deckLimitID, language: italian)
        XCTAssertEqual(matching.count, 1)
        XCTAssertEqual(matching.first?.language, italian)
    }

    func test_card_bySet_filtersByLanguage() async throws {
        let database = try makeDatabase()
        let cardRepo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let englishSet = makeSet(language: english)
        let englishCard = makeCard(CardFixture(baseID: "sv10-001", name: "Pikachu", language: english))
        let italianCard = makeCard(CardFixture(baseID: "sv10-001", name: "Pikachu", language: italian))
        try await cardRepo.upsert([englishCard, italianCard])

        let englishMatch = try await cardRepo.cards(set: englishSet)
        XCTAssertEqual(englishMatch.count, 1)
        XCTAssertEqual(englishMatch.first?.language, english)
    }

    func test_card_bySet_mergesFallbackRulesWhenPrimaryRulesAreEmpty() async throws {
        let database = try makeDatabase()
        let cardRepo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let italianSet = makeSet(language: italian)
        let fallbackRules: [CardRuleBlock] = [
            .attack(CardAttack(name: "Fallback Attack", text: "Fallback text"))
        ]
        let italianCard = makeCard(CardFixture(baseID: "sv10-001", name: "Nome Italiano", language: italian))
        let englishCard = makeCard(CardFixture(baseID: "sv10-001", name: "English Name", language: english, rules: fallbackRules))

        try await cardRepo.upsert([italianCard, englishCard])

        let cards = try await cardRepo.cards(set: italianSet)

        XCTAssertEqual(cards.first?.rules, fallbackRules)
        XCTAssertEqual(cards.first?.language, italian)
        XCTAssertEqual(cards.first?.name, "Nome Italiano")
        XCTAssertEqual(cards.first?.identity, italianCard.identity)
    }

    func test_card_bySet_keepsPrimaryRulesWhenPresent() async throws {
        let database = try makeDatabase()
        let cardRepo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let italianSet = makeSet(language: italian)
        let primaryRules: [CardRuleBlock] = [
            .attack(CardAttack(name: "Attacco", text: "Testo IT"))
        ]
        let fallbackRules: [CardRuleBlock] = [
            .attack(CardAttack(name: "Fallback Attack", text: "Fallback text"))
        ]
        let italianCard = makeCard(CardFixture(baseID: "sv10-001", name: "Nome Italiano", language: italian, rules: primaryRules))
        let englishCard = makeCard(CardFixture(baseID: "sv10-001", name: "English Name", language: english, rules: fallbackRules))

        try await cardRepo.upsert([italianCard, englishCard])

        let cards = try await cardRepo.cards(set: italianSet)

        XCTAssertEqual(cards.first?.rules, primaryRules)
    }

    func test_card_bySet_withoutFallbackReturnsPrimaryUnchanged() async throws {
        let database = try makeDatabase()
        let cardRepo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let italianSet = makeSet(language: italian)
        let italianCard = makeCard(CardFixture(baseID: "sv10-001", name: "Nome Italiano", language: italian))

        try await cardRepo.upsert([italianCard])

        let cards = try await cardRepo.cards(set: italianSet)

        XCTAssertEqual(cards.first, italianCard)
    }

    func test_card_bySet_englishDoesNotUseFallback() async throws {
        let database = try makeDatabase()
        let cardRepo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let englishSet = makeSet(language: english)
        let italianRules: [CardRuleBlock] = [
            .attack(CardAttack(name: "Attacco", text: "Testo IT"))
        ]
        let englishCard = makeCard(CardFixture(baseID: "sv10-001", name: "English Name", language: english))
        let italianCard = makeCard(CardFixture(baseID: "sv10-001", name: "Nome Italiano", language: italian, rules: italianRules))

        try await cardRepo.upsert([englishCard, italianCard])

        let cards = try await cardRepo.cards(set: englishSet)

        XCTAssertEqual(cards.first?.rules, [])
    }

    func test_card_bySet_mergesFallbackRulesForAllMatchingCards() async throws {
        let database = try makeDatabase()
        let cardRepo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        let italianSet = makeSet(language: italian)
        let firstCollector = CollectorNumber(full: "001/200", numerator: "001", denominator: "200", numeric: 1)
        let secondCollector = CollectorNumber(full: "002/200", numerator: "002", denominator: "200", numeric: 2)
        let firstRules: [CardRuleBlock] = [
            .attack(CardAttack(name: "First Fallback", text: "First text"))
        ]
        let secondRules: [CardRuleBlock] = [
            .attack(CardAttack(name: "Second Fallback", text: "Second text"))
        ]
        let firstItalian = makeCard(CardFixture(
            baseID: "sv10-001",
            name: "Primo",
            language: italian,
            collectorNumber: firstCollector
        ))
        let secondItalian = makeCard(CardFixture(
            baseID: "sv10-002",
            name: "Secondo",
            language: italian,
            collectorNumber: secondCollector
        ))
        let firstEnglish = makeCard(CardFixture(
            baseID: "sv10-001",
            name: "First",
            language: english,
            collectorNumber: firstCollector,
            rules: firstRules
        ))
        let secondEnglish = makeCard(CardFixture(
            baseID: "sv10-002",
            name: "Second",
            language: english,
            collectorNumber: secondCollector,
            rules: secondRules
        ))

        try await cardRepo.upsert([firstItalian, secondItalian, firstEnglish, secondEnglish])

        let cards = try await cardRepo.cards(set: italianSet)
        let cardsByCollector = Dictionary(uniqueKeysWithValues: cards.map { ($0.collectorNumber.full, $0) })

        XCTAssertEqual(cardsByCollector["001/200"]?.rules, firstRules)
        XCTAssertEqual(cardsByCollector["002/200"]?.rules, secondRules)
        XCTAssertEqual(cardsByCollector["001/200"]?.name, "Primo")
        XCTAssertEqual(cardsByCollector["002/200"]?.name, "Secondo")
    }

    // MARK: - Set persistence

    func test_set_upsertAndFetchBySeries() async throws {
        let database = try makeDatabase()
        let setRepo = try XCTUnwrap(database.cardSetRepository as? GRDBCardSetRepository)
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

    // MARK: - Pricing

    func test_pricing_upsertAndFetchRoundTrip() async throws {
        let database = try makeDatabase()
        let pricing = CardPricing(
            variantID: "sv10-001_en-US",
            language: english,
            sourceProvider: .tcgDex,
            refreshedAt: "2026-06-27T21:03:49.996Z",
            entries: [
                CardPriceEntry(
                    market: .tcgPlayer,
                    currencyCode: "USD",
                    productID: "487828",
                    variant: "normal",
                    updatedAt: "2026-06-27T21:03:49.996Z",
                    low: 0.01,
                    mid: 0.15,
                    high: 19.98,
                    marketPrice: 0.08
                )
            ]
        )

        try await database.cardPricingRepository.save([pricing])

        let stored = try await database.cardPricingRepository.pricing(for: "sv10-001_en-US")
        XCTAssertEqual(stored, pricing)
        let englishPricing = try await database.cardPricingRepository.pricing(language: english)
        XCTAssertEqual(englishPricing, [pricing])
    }

    func test_eraseAllRows_clearsEverything() async throws {
        let database = try makeDatabase()
        let cardRepo = try XCTUnwrap(database.cardRepository as? GRDBCardRepository)
        try await cardRepo.upsert([makeCard(CardFixture(baseID: "x-1", name: "A", language: english))])
        try await database.cardPricingRepository.save([
            CardPricing(
                variantID: "x-1_en-US",
                language: english,
                sourceProvider: .tcgDex,
                entries: [
                    CardPriceEntry(market: .tcgPlayer, currencyCode: "USD")
                ]
            )
        ])
        try await database.eraseAllRows()
        let count = try await cardRepo.cardCount()
        XCTAssertEqual(count, 0)
        let pricing = try await database.cardPricingRepository.pricing(language: english)
        XCTAssertTrue(pricing.isEmpty)
    }
}
