import GRDB
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class AnniversaryCatalogAliasesTests: XCTestCase {
    private let italian = CardLanguage.appDefault

    private func printing(
        number: String = "001", suffix: String = "", foil: String?, image: String = "001",
        set: String = "30th", language: CardLanguage = .appDefault, front: URL? = nil,
        archetypeID: String? = nil, illustrator: String? = nil
    ) -> PokemonCard {
        let id = "\(set)-\(number)_\(language.identifier)\(suffix)"
        return PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: "exeggcute", deckLimitID: "exeggcute", localizedNameKey: "exeggcute",
                archetypeID: archetypeID
            ),
            name: printingName(number), cardType: .pokemon, language: language, setCode: set, setAbbreviation: "30C",
            collectorNumber: CollectorNumber(full: number, numerator: number, denominator: "128", numeric: Int(number)),
            illustrator: illustrator, foil: foil.map { CardFoil(type: $0) }, sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: front ?? URL(string: "https://assets.example.com/\(image).webp"))
        )
    }

    private func printingName(_ number: String) -> String {
        switch number {
        case "010": return "Ninetales"
        case "011", "130": return "Moltres"
        default: return "Exeggcute"
        }
    }

    private func fixture() -> [PokemonCard] {
        let stamp = "normal+stamp-30th-anniversary"
        return [
            printing(foil: stamp),
            printing(suffix: "__holo", foil: "holo"),
            printing(suffix: "__" + stamp, foil: stamp),
            printing(suffix: "__holo+foil-exclusive", foil: "holo+foil-exclusive"),
            printing(number: "002", foil: stamp, image: "002"),
            printing(number: "002", suffix: "__holo", foil: "holo", image: "002-product-photo"),
            printing(number: "003", suffix: "__holo", foil: "holo", image: "003-no-primary"),
            printing(foil: stamp, set: "30th-c"),
            printing(suffix: "__holo", foil: "holo", set: "30th-c"),
            printing(foil: nil, language: .english),
            printing(suffix: "__holo", foil: "holo", language: .english)
        ]
    }

    func testBrowseHidesOnlyVerifiedAliasesAndSavedIDsStillResolve() async throws {
        let db = try AppDatabase.inMemory()
        let repo = try XCTUnwrap(db.cardRepository as? GRDBCardRepository)
        let cards = fixture()
        try await repo.upsert(cards)
        let all = try await repo.cards()
        XCTAssertEqual(Set(all.map(\.id)), Set(cards.enumerated().filter { !(1...2).contains($0.offset) }.map { $0.element.id }))
        let shouldShow = Set([cards[0].id, cards[3].id, cards[4].id, cards[5].id, cards[6].id])
        let scoped = try await repo.cards(setCode: "30th", language: italian)
        XCTAssertEqual(Set(scoped.map(\.id)), shouldShow)
        let summaries = try await repo.cardSummaries(language: italian)
        XCTAssertEqual(Set(summaries.filter { $0.setCode == "30th" }.map(\.id)), shouldShow)
        let searched = try await repo.cards(matchingName: "Exeggcute", language: italian)
        XCTAssertFalse(searched.contains { $0.id == cards[1].id || $0.id == cards[2].id })
        let byKey = try await repo.cards(variantIDs: [], deckLimitIDs: ["exeggcute"], functionalCardIDs: [])
        XCTAssertFalse(byKey.contains { $0.id == cards[1].id || $0.id == cards[2].id })
        let saved = try await repo.card(id: cards[1].id, language: italian)
        XCTAssertEqual(saved.id, cards[1].id)
        let savedBatch = try await repo.cards(variantIDs: [cards[2].id], deckLimitIDs: [], functionalCardIDs: [])
        XCTAssertEqual(savedBatch.map(\.id), [cards[2].id])
    }

    func testExistingLocalCopiesAreConsolidatedPerLanguageAndNotAddedTwice() async throws {
        let db = try AppDatabase.inMemory()
        let repo = try XCTUnwrap(db.cardRepository as? GRDBCardRepository)
        let cards = fixture()
        try await repo.upsert(cards)
        try await db.cardOwnershipRepository.saveAll([
            CardOwnership(variantID: cards[0].id, copiesByLanguage: [italian.identifier: 1, CardLanguage.english.identifier: 1]),
            CardOwnership(variantID: cards[1].id, copiesCount: 2),
            CardOwnership(variantID: cards[2].id, copiesByLanguage: [CardLanguage.english.identifier: 3]),
            CardOwnership(variantID: cards[3].id, copiesCount: 1)
        ])
        for _ in 0..<2 {
            let reopened = try AppDatabase(dbWriter: db.dbWriter)
            let owned = try await reopened.cardOwnershipRepository.ownerships().dictionaryByVariantID()
            XCTAssertEqual(owned[cards[0].id]?.copiesByLanguage, [italian.identifier: 3, CardLanguage.english.identifier: 4])
            XCTAssertNil(owned[cards[1].id])
            XCTAssertNil(owned[cards[2].id])
            XCTAssertEqual(owned[cards[3].id]?.copiesCount, 1)
        }
    }

    func testNinetalesArtworkLocaleRefreshFoldsOnlyLegacyHoloAndKeepsCopies() async throws {
        let db = try AppDatabase.inMemory()
        let repo = try XCTUnwrap(db.cardRepository as? GRDBCardRepository)
        let itFront = URL(string: "https://assets.tcgdex.net/it/me/30th/010/high.webp")
        let enFront = URL(string: "https://assets.tcgdex.net/en/me/30th/010/high.webp")
        let primary = printing(number: "010", foil: "normal+stamp-30th-anniversary", front: itFront)
        let phantom = printing(number: "010", suffix: "__holo", foil: "holo", front: enFront)
        let event = printing(number: "010", suffix: "__holo+stamp-league", foil: "holo+stamp-league", front: itFront)
        let english = printing(number: "010", foil: "normal+stamp-30th-anniversary", language: .english, front: enFront)
        try await repo.upsert([phantom, event, english])
        try await db.cardOwnershipRepository.saveAll([
            CardOwnership(variantID: phantom.id, copiesByLanguage: [italian.identifier: 2, CardLanguage.english.identifier: 3]),
            CardOwnership(variantID: event.id, copiesCount: 1),
            CardOwnership(variantID: english.id, copiesCount: 4)
        ])

        // The regular sync path adds the refreshed artwork, not a fresh database.
        try await repo.upsert([primary])
        try await repo.upsert([primary])
        let printings = try await FindCatalogPrintingsUseCase().execute(for: primary, in: repo)
        XCTAssertEqual(Set(printings.map(\.id)), [primary.id, event.id])
        let openedFromAnOldLink = try await repo.cardForBrowsing(id: phantom.id, language: italian)
        XCTAssertEqual(openedFromAnOldLink.id, primary.id)
        let exactSavedReference = try await repo.card(id: phantom.id, language: italian)
        XCTAssertEqual(exactSavedReference.id, phantom.id)
        let eventFromBrowsing = try await repo.cardForBrowsing(id: event.id, language: italian)
        XCTAssertEqual(eventFromBrowsing.id, event.id)
        let owned = try await db.cardOwnershipRepository.ownerships().dictionaryByVariantID()
        XCTAssertEqual(owned[primary.id]?.copiesByLanguage, [italian.identifier: 2, CardLanguage.english.identifier: 3])
        XCTAssertNil(owned[phantom.id])
        XCTAssertEqual(owned[event.id]?.copiesCount, 1)
        XCTAssertEqual(owned[english.id]?.copiesCount, 4)
    }

    func testInstalledCatalogHoloEncodingMergesCopiesAndKeepsMoltres130() async throws {
        let db = try AppDatabase.inMemory()
        let repo = try XCTUnwrap(db.cardRepository as? GRDBCardRepository)
        let regularArt = URL(string: "https://assets.tcgdex.net/it/me/30th/011/high.webp")
        let alternateArt = URL(string: "https://assets.tcgdex.net/it/me/30th/130/high.webp")
        // The abbreviated fixture has no rules. Use the same verified
        // family evidence that the actual catalog mapper provides.
        let regularFamily = try XCTUnwrap(MalieReprintIndex.archetypeID(
            baseID: "30th-011", deckLimitID: "decklimit_pokemon_moltres", language: italian
        ))
        let alternateFamily = try XCTUnwrap(MalieReprintIndex.archetypeID(
            baseID: "30th-130", deckLimitID: "decklimit_pokemon_moltres", language: italian
        ))
        let regular = printing(number: "011", foil: "normal+stamp-30th-anniversary", front: regularArt, archetypeID: regularFamily)
        let phantom = printing(number: "011", suffix: "__dex_686f6c6f", foil: "Holo", front: regularArt)
        let alternate = printing(number: "130", foil: "holo+stamp-30th-anniversary", front: alternateArt, archetypeID: alternateFamily)
        let distinctArt = printing(number: "011", suffix: "__holo", foil: "holo", image: "011-special-product")
        try await repo.upsert([regular, phantom, alternate, distinctArt])
        try await db.cardOwnershipRepository.saveAll([
            CardOwnership(variantID: regular.id, copiesByLanguage: [italian.identifier: 1]),
            CardOwnership(variantID: phantom.id, copiesByLanguage: [italian.identifier: 2, CardLanguage.english.identifier: 1]),
            CardOwnership(variantID: alternate.id, copiesByLanguage: [italian.identifier: 4])
        ])

        for _ in 0..<2 {
            let reopened = try AppDatabase(dbWriter: db.dbWriter)
            let saved = try await reopened.cardOwnershipRepository.ownerships().dictionaryByVariantID()
            XCTAssertEqual(saved[regular.id]?.copiesByLanguage, [italian.identifier: 3, CardLanguage.english.identifier: 1])
            XCTAssertNil(saved[phantom.id])
            XCTAssertEqual(saved[alternate.id]?.copiesByLanguage, [italian.identifier: 4])
        }

        let printings = try await FindCatalogPrintingsUseCase().execute(for: regular, in: repo)
        XCTAssertEqual(Set(printings.map(\.id)), [regular.id, alternate.id, distinctArt.id])
        let oldLink = try await repo.cardForBrowsing(id: phantom.id, language: italian)
        XCTAssertEqual(oldLink.id, regular.id)
        let exact = try await repo.card(id: phantom.id, language: italian)
        XCTAssertEqual(exact.id, phantom.id)
    }

    func testDescriptorAliasAcrossSetsKeepsDistinctHoloAndArtwork() async throws {
        let db = try AppDatabase.inMemory()
        let repo = try XCTUnwrap(db.cardRepository as? GRDBCardRepository)
        let finish = "normal+stamp-collection"
        let primary = printing(foil: finish, set: "sample", illustrator: "Artist")
        let alias = printing(suffix: "__" + finish, foil: finish, set: "sample")
        let holo = printing(suffix: "__holo", foil: "holo", set: "sample")
        let second = printing(number: "002", foil: finish, set: "sample")
        let distinct = printing(number: "002", suffix: "__" + finish, foil: finish, image: "alternate", set: "sample")
        let third = printing(number: "003", foil: finish, set: "sample", illustrator: "Artist")
        let distinctIllustrator = printing(number: "003", suffix: "__" + finish, foil: finish, set: "sample", illustrator: "Other")
        try await repo.upsert([alias, holo, second, distinct, third, distinctIllustrator])
        try await db.cardOwnershipRepository.saveAll([
            CardOwnership(variantID: alias.id, copiesByLanguage: [italian.identifier: 2, CardLanguage.english.identifier: 1]),
            CardOwnership(variantID: holo.id, copiesCount: 1)
        ])
        try await repo.upsert([primary])
        try await repo.upsert([primary])
        let visible = try await repo.cards(setCode: "sample", language: italian)
        XCTAssertEqual(Set(visible.map(\.id)), [primary.id, holo.id, second.id, distinct.id, third.id, distinctIllustrator.id])
        let oldLink = try await repo.cardForBrowsing(id: alias.id, language: italian)
        XCTAssertEqual(oldLink.id, primary.id)
        let exact = try await repo.card(id: alias.id, language: italian)
        XCTAssertEqual(exact.id, alias.id)
        let ownership = try await db.cardOwnershipRepository.ownerships().dictionaryByVariantID()
        XCTAssertEqual(ownership[primary.id]?.copiesByLanguage, [italian.identifier: 2, CardLanguage.english.identifier: 1])
        XCTAssertNil(ownership[alias.id])
        XCTAssertEqual(ownership[holo.id]?.copiesCount, 1)
    }

}
