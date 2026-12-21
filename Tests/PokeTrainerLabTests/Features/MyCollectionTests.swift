import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

/// "La mia collezione" pipeline: search by name/number/illustrator,
/// filters, grouped vs separate variants, sorting, pagination, and
/// the batch data path (ownership + summary projection for exactly
/// the owned printings, never the full catalog).
@MainActor
final class MyCollectionTests: XCTestCase {
    private func summary(
        id: String,
        name: String = "Gengar ex",
        setCode: String = "30c",
        abbreviation: String = "30C",
        number: String = "154",
        numeric: Int? = 154,
        language: CardLanguage = .appDefault,
        cardType: CardType = .pokemon,
        rarity: String? = "DOUBLE RARE",
        foil: CardFoil? = nil,
        illustrator: String? = "5ban Graphics",
        functionalCardID: String? = nil,
        artwork: URL? = nil
    ) -> CardSummary {
        CardSummary(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: functionalCardID ?? "f-\(id)",
                deckLimitID: "d-\(name)", localizedNameKey: "l-\(id)"
            ),
            name: name, cardType: cardType, language: language,
            setCode: setCode, setAbbreviation: abbreviation,
            collectorNumber: CollectorNumber(
                full: "\(number)/198", numerator: number,
                denominator: "198", numeric: numeric
            ),
            rarity: rarity.map { CardRarity(designation: $0) },
            foil: foil, illustrator: illustrator,
            sourceProvider: .tcgDex, images: CardImages(front: artwork)
        )
    }

    private func entry(
        _ summary: CardSummary, copies: Int = 1,
        updatedAt: Date? = nil, priceEUR: Double? = nil
    ) -> MyCollectionEntry {
        MyCollectionEntry(
            summary: summary, copies: copies,
            updatedAt: updatedAt, priceEUR: priceEUR
        )
    }

    private func items(
        _ entries: [MyCollectionEntry],
        query: String = "",
        filters: MyCollectionFilters = MyCollectionFilters(),
        grouping: MyCollectionGrouping = .separate,
        sort: MyCollectionSort = .name,
        ascending: Bool = true
    ) -> [MyCollectionDisplayItem] {
        MyCollectionLogic.displayItems(
            entries: entries, query: query, filters: filters,
            grouping: grouping, sort: sort, ascending: ascending
        )
    }

    func testShowcasePrefersArtworkAndDoesNotRepeatTheFeaturedPrinting() {
        let artwork = URL(string: "https://example.com/card.webp")
        let older = entry(summary(id: "old"), updatedAt: nil)
        let feature = entry(
            summary(id: "art", number: "1", functionalCardID: "shared", artwork: artwork),
            updatedAt: Date(timeIntervalSince1970: 2)
        )
        let foil = entry(
            summary(id: "foil", number: "1", functionalCardID: "shared"),
            updatedAt: Date(timeIntervalSince1970: 1)
        )
        let newest = entry(summary(id: "new", number: "2"), updatedAt: Date(timeIntervalSince1970: 3))
        let showcase = MyCollectionShowcase(entries: [older, foil, feature, newest])

        XCTAssertEqual(showcase.featured?.variantID, "art")
        XCTAssertEqual(showcase.recent.map(\.variantID), ["new"])
    }

    func testShowcaseSetProgressFoldsFoilsAndKeepsLanguagesSeparate() {
        let italian = CardLanguage.appDefault
        let date = Date(timeIntervalSince1970: 2)
        let owned = (1 ... 3).map { number in
            entry(summary(id: "it-\(number)", number: "\(number)", language: italian), updatedAt: date)
        }
        let foil = entry(summary(id: "foil", number: "1", language: italian, functionalCardID: "f-it-1"))
        let english = entry(summary(id: "en-1", number: "1", language: .english))
        let showcase = MyCollectionShowcase(entries: owned + [foil, english])
        let sets = [italian, .english].map {
            CardSet(id: $0.identifier, code: "30c", name: $0.identifier, abbreviation: "30C",
                    language: $0, recordsCount: 4, seriesID: "sv", sortOrder: 0)
        }

        let progress = showcase.progress(in: sets)
        XCTAssertEqual(progress.featured?.owned, 3)
        XCTAssertEqual(progress.nearComplete.map(\.id), [italian.identifier])
        XCTAssertEqual(progress.nearComplete.first?.missing, 1)
        XCTAssertTrue(showcase.progress(in: []).nearComplete.isEmpty)
    }

    // MARK: - Search

    func testSearchMatchesNameNumberAndIllustrator() {
        let gengar = entry(summary(id: "g1"))
        let pikachu = entry(summary(
            id: "p1", name: "Pikachu", number: "025", numeric: 25,
            illustrator: "Atsuko Nishida"
        ))
        let all = [gengar, pikachu]
        XCTAssertEqual(items(all, query: "gengar").map(\.id), [gengar.id])
        XCTAssertEqual(items(all, query: "154").map(\.id), [gengar.id])
        XCTAssertEqual(items(all, query: "154/198").map(\.id), [gengar.id])
        XCTAssertEqual(items(all, query: "5ban").map(\.id), [gengar.id])
        XCTAssertEqual(items(all, query: "nishida pikachu").map(\.id), [pikachu.id])
        XCTAssertTrue(items(all, query: "charizard").isEmpty)
        XCTAssertEqual(items(all, query: "  ").count, 2)
    }

    // MARK: - Filters

    func testFiltersCombine() {
        let regular = entry(summary(id: "a"), copies: 4, priceEUR: 5)
        let reverse = entry(
            summary(id: "b", foil: CardFoil(type: "holo", mask: "reverse")),
            copies: 1, priceEUR: 60
        )
        let trainer = entry(
            summary(
                id: "c", name: "Boss's Orders", number: "172", numeric: 172,
                cardType: .trainer, rarity: "UNCOMMON", illustrator: nil
            ),
            copies: 2
        )
        let all = [regular, reverse, trainer]

        var filters = MyCollectionFilters()
        filters.finish = .reverse
        XCTAssertEqual(items(all, filters: filters).map(\.id), [reverse.id])

        filters = MyCollectionFilters()
        filters.copies = .playset
        XCTAssertEqual(items(all, filters: filters).map(\.id), [regular.id])

        filters = MyCollectionFilters()
        filters.price = .over50
        XCTAssertEqual(items(all, filters: filters).map(\.id), [reverse.id])

        filters = MyCollectionFilters()
        filters.price = .unpriced
        XCTAssertEqual(items(all, filters: filters).map(\.id), [trainer.id])

        filters = MyCollectionFilters()
        filters.cardType = .trainer
        filters.rarity = "UNCOMMON"
        filters.setCode = "30c"
        filters.language = .appDefault
        XCTAssertEqual(items(all, filters: filters).map(\.id), [trainer.id])
        XCTAssertEqual(filters.activeCount, 4)
    }

    // MARK: - Grouping

    func testGroupedFoldsVariantsSeparateKeepsThem() {
        let regular = entry(summary(id: "g-reg"), copies: 2, priceEUR: 40)
        let reverse = entry(
            summary(id: "g-rev", foil: CardFoil(type: "holo", mask: "reverse")),
            copies: 1, priceEUR: 55
        )
        let other = entry(summary(id: "p1", name: "Pikachu", number: "025", numeric: 25))

        let grouped = items([reverse, regular, other], grouping: .grouped)
        XCTAssertEqual(grouped.count, 2)
        let gengar = grouped.first { $0.variantCount == 2 }
        XCTAssertEqual(gengar?.totalCopies, 3)
        XCTAssertEqual(gengar?.representative.id, regular.id)
        XCTAssertEqual(gengar?.priceEUR, 55)

        let separate = items([reverse, regular, other], grouping: .separate)
        XCTAssertEqual(separate.count, 3)
    }

    // MARK: - Sorting

    func testSortByPriceMissingLastBothDirections() {
        let cheap = entry(summary(id: "a", name: "Abra"), priceEUR: 1)
        let pricey = entry(summary(id: "b", name: "Blastoise"), priceEUR: 90)
        let unpriced = entry(summary(id: "c", name: "Charmander"))
        let zeroPriced = entry(summary(id: "d", name: "Ditto"), priceEUR: 0)
        XCTAssertNil(zeroPriced.priceEUR)

        let descending = items(
            [cheap, unpriced, pricey], sort: .price, ascending: false
        )
        XCTAssertEqual(descending.map(\.id), [pricey.id, cheap.id, unpriced.id])
        let ascending = items(
            [cheap, unpriced, pricey], sort: .price, ascending: true
        )
        XCTAssertEqual(ascending.map(\.id), [cheap.id, pricey.id, unpriced.id])
    }

    func testSortByDateSetAndName() {
        let old = entry(
            summary(id: "a", name: "Zapdos", setCode: "me1", abbreviation: "MEG",
                    number: "010", numeric: 10),
            updatedAt: Date(timeIntervalSince1970: 100)
        )
        let recent = entry(
            summary(id: "b", name: "Abra", setCode: "30c", abbreviation: "30C",
                    number: "002", numeric: 2),
            updatedAt: Date(timeIntervalSince1970: 200)
        )
        let unstamped = entry(summary(id: "c", name: "Mew", number: "001", numeric: 1))
        let all = [old, recent, unstamped]

        XCTAssertEqual(
            items(all, sort: .dateAdded, ascending: false).map(\.id),
            [recent.id, old.id, unstamped.id]
        )
        XCTAssertEqual(
            items(all, sort: .name, ascending: true).map(\.id),
            [recent.id, unstamped.id, old.id]
        )
        // Set sort: 30C before MEG, collector number inside the set.
        XCTAssertEqual(
            items(all, sort: .set, ascending: true).map(\.id),
            [unstamped.id, recent.id, old.id]
        )
    }

    func testPaginationPrefix() {
        let many = (0 ..< 130).map { (index: Int) in
            entry(summary(id: "c\(index)", name: "Card \(index)", number: "\(index)", numeric: index))
        }
        let all = items(many)
        XCTAssertEqual(
            MyCollectionLogic.page(items: all, visibleCount: MyCollectionLogic.pageSize).count,
            60
        )
        XCTAssertEqual(MyCollectionLogic.page(items: all, visibleCount: 120).count, 120)
        XCTAssertEqual(MyCollectionLogic.page(items: all, visibleCount: 999).count, 130)
    }

    // MARK: - Entry building

    func testBuildEntriesPerCopyLanguageAndLegacy() {
        let italian = summary(id: "g1", language: .appDefault)
        let english = summary(id: "g1", name: "Gengar ex", language: .english)
        let legacy = summary(id: "p1", name: "Pikachu", number: "025", numeric: 25)
        let ownerships = [
            CardOwnership(
                variantID: "g1",
                copiesByLanguage: ["it-IT": 2, "en-US": 1],
                updatedAt: Date(timeIntervalSince1970: 10)
            ),
            CardOwnership(variantID: "p1", copiesCount: 3),
            CardOwnership(variantID: "missing", copiesCount: 1),
            CardOwnership(variantID: "zero", copiesCount: 0)
        ]
        let entries = MyCollectionLogic.buildEntries(
            ownerships: ownerships,
            summaries: [english, italian, legacy],
            priceEURByKey: ["g1|en-US": 50, "g1": 40],
            preferredLanguage: .appDefault
        )
        XCTAssertEqual(entries.count, 3)
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        XCTAssertEqual(byID["g1|it-IT"]?.copies, 2)
        XCTAssertEqual(byID["g1|it-IT"]?.priceEUR, 40)
        XCTAssertEqual(byID["g1|en-US"]?.copies, 1)
        XCTAssertEqual(byID["g1|en-US"]?.priceEUR, 50)
        XCTAssertEqual(byID["p1|it-IT"]?.copies, 3)
    }

    // MARK: - View model batch path

    private final class CallLog: @unchecked Sendable {
        var summaryBatchSizes: [Int] = []
        var fullCatalogCalls = 0
        var pricingBatches: [[String]] = []
    }

    private struct CardStub: CardRepository {
        let stored: [CardSummary]
        let log: CallLog

        func cards() async throws -> [PokemonCard] {
            log.fullCatalogCalls += 1
            return []
        }

        func cards(set _: CardSet) async throws -> [PokemonCard] { [] }
        func card(
            id _: PokemonCard.ID, language _: CardLanguage
        ) async throws -> PokemonCard { throw CardRepositoryError.cardNotFound(id: "x") }

        func cards(
            matchingDeckLimitID _: String, language _: CardLanguage
        ) async throws -> [PokemonCard] { [] }

        func cards(
            matchingName _: String, language _: CardLanguage
        ) async throws -> [PokemonCard] { [] }

        func cards(
            setAbbreviation _: String, collectorNumber _: String,
            language _: CardLanguage
        ) async throws -> [PokemonCard] { [] }

        func cardSummaries(variantIDs: [String]) async throws -> [CardSummary] {
            log.summaryBatchSizes.append(variantIDs.count)
            let wanted = Set(variantIDs)
            return stored.filter { wanted.contains($0.id) }
        }
    }

    private struct OwnershipStub: CardOwnershipRepository {
        let stored: [CardOwnership]
        func ownerships() async throws -> [CardOwnership] { stored }
        func ownership(for variantID: String) async throws -> CardOwnership? {
            stored.first { $0.variantID == variantID }
        }

        func save(_: CardOwnership) async throws {}
        func deleteOwnership(for _: String) async throws {}
    }

    private struct PricingStub: CardPricingRepository {
        let log: CallLog
        func pricing(for _: String) async throws -> CardPricing? { nil }
        func pricing(language _: CardLanguage) async throws -> [CardPricing] {
            XCTFail("Should not load complete language pricing")
            return []
        }
        func pricing(variantIDs: [String]) async throws -> [CardPricing] {
            log.pricingBatches.append(variantIDs)
            guard variantIDs.contains("g1") else { return [] }
            return [
                CardPricing(
                    variantID: "g1", language: .appDefault, sourceProvider: .tcgDex,
                    entries: [
                        CardPriceEntry(
                            market: .cardmarket, currencyCode: "EUR", low: 44.10
                        )
                    ]
                )
            ]
        }

        func save(_: [CardPricing]) async throws {}
    }

    func testLargeCollectionMakesOneSummaryRequestAndKeepsFilterOptions() async {
        let log = CallLog()
        let summaries = (0 ..< 1_003).map { (index: Int) in
            summary(id: "bulk-\(index)", name: "Card \(index)", number: "\(index)", numeric: index)
        }
        let model = MyCollectionViewModel(
            cardRepository: CardStub(stored: summaries, log: log),
            cardOwnershipRepository: OwnershipStub(stored: summaries.map {
                CardOwnership(variantID: $0.id, copiesCount: 1)
            })
        )

        await model.load()

        XCTAssertEqual(log.summaryBatchSizes, [1_003])
        XCTAssertEqual(log.fullCatalogCalls, 0)
        XCTAssertEqual(model.totalCopies, 1_003)
        XCTAssertEqual(model.availableSets.map(\.code), Array(Set(summaries.map(\.setCode))).sorted())
        XCTAssertEqual(model.availableCardTypes, [.pokemon])
        XCTAssertEqual(model.availableLanguages, Array(Set(summaries.map(\.language))).sorted())
    }

    func testViewModelLoadsOwnedBatchOnlyAndPaginates() async {
        let log = CallLog()
        let summaries = [summary(id: "g1")]
            + (0 ..< 130).map { (index: Int) in
                summary(id: "c\(index)", name: "Card \(index)", number: "\(index)", numeric: index)
            }
        let ownerships = summaries.map {
            CardOwnership(variantID: $0.id, copiesCount: 1)
        }
        let viewModel = MyCollectionViewModel(
            cardRepository: CardStub(stored: summaries, log: log),
            cardOwnershipRepository: OwnershipStub(stored: ownerships),
            cardPricingRepository: PricingStub(log: log),
            preferredLanguage: .appDefault
        )
        await viewModel.load()

        XCTAssertTrue(viewModel.hasLoadedOnce)
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertEqual(viewModel.totalPrintings, 131)
        XCTAssertEqual(log.fullCatalogCalls, 0)
        XCTAssertEqual(log.summaryBatchSizes, [131])
        XCTAssertEqual(log.pricingBatches.map { Set($0) }, [Set(ownerships.map(\.variantID))])
        XCTAssertEqual(
            viewModel.entries.first { $0.variantID == "g1" }?.priceEUR, 44.10
        )
        XCTAssertEqual(viewModel.visibleItems.count, MyCollectionLogic.pageSize)
        XCTAssertTrue(viewModel.hasMorePages)

        if let last = viewModel.visibleItems.last {
            viewModel.loadMoreIfNeeded(currentItemID: last.id)
        }
        XCTAssertEqual(viewModel.visibleItems.count, 120)

        viewModel.searchText = "5ban"
        await viewModel.waitForDisplayUpdate()
        XCTAssertEqual(viewModel.displayItems.count, 131)

        viewModel.searchText = "no-such-card"
        viewModel.searchText = "gengar"
        await viewModel.waitForDisplayUpdate()
        XCTAssertEqual(viewModel.displayItems.count, 1)
        XCTAssertEqual(viewModel.visibleItems.count, 1)
        XCTAssertEqual(viewModel.visibleItems.first?.representative.variantID, "g1")
    }
}
