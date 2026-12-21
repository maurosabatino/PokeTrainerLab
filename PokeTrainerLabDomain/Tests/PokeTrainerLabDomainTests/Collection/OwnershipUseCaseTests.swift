import XCTest
@testable import PokeTrainerLabDomain

final class OwnershipUseCaseTests: XCTestCase {

    func test_increment_createsRowWhenMissing() async throws {
        let repo = InMemoryCardOwnershipRepository()
        let useCase = UpdateCardOwnershipUseCase()
        let updated = try await useCase.increment(variantID: "x1", repository: repo)
        XCTAssertEqual(updated.copiesCount, 1)
        let stored = try await repo.ownership(for: "x1")
        XCTAssertEqual(stored?.copiesCount, 1)
    }

    func test_decrementFromOneDeletesOwnership() async throws {
        let repo = InMemoryCardOwnershipRepository(initial: [
            CardOwnership(variantID: "x1", copiesCount: 1)
        ])
        let useCase = UpdateCardOwnershipUseCase()
        let updated = try await useCase.decrement(variantID: "x1", repository: repo)
        XCTAssertEqual(updated.copiesCount, 0)
        let stored = try await repo.ownership(for: "x1")
        XCTAssertNil(stored)
    }

    func test_decrementWhenMissingDoesNotCreateOwnership() async throws {
        let repo = InMemoryCardOwnershipRepository()
        let useCase = UpdateCardOwnershipUseCase()
        let updated = try await useCase.decrement(variantID: "x1", repository: repo)
        XCTAssertEqual(updated.copiesCount, 0)
        let stored = try await repo.ownership(for: "x1")
        XCTAssertNil(stored)
    }

    func test_decrementFromMultipleCopiesSavesReducedOwnership() async throws {
        let repo = InMemoryCardOwnershipRepository(initial: [
            CardOwnership(variantID: "x1", copiesCount: 3)
        ])
        let useCase = UpdateCardOwnershipUseCase()
        let updated = try await useCase.decrement(variantID: "x1", repository: repo)
        XCTAssertEqual(updated.copiesCount, 2)
        let stored = try await repo.ownership(for: "x1")
        XCTAssertEqual(stored?.copiesCount, 2)
    }

    func test_addCardsToCollection_addsOneCopyEach() async throws {
        let repo = InMemoryCardOwnershipRepository(initial: [
            CardOwnership(variantID: "x1", copiesCount: 1)
        ])
        let useCase = AddCardsToCollectionUseCase()
        try await useCase.execute(variantIDs: ["x1", "x2", "x2"], repository: repo)
        let updated = try await repo.ownerships()
        let byID = Dictionary(uniqueKeysWithValues: updated.map { ($0.variantID, $0) })
        XCTAssertEqual(byID["x1"]?.copiesCount, 2)
        XCTAssertEqual(byID["x2"]?.copiesCount, 1)
    }

    func test_languageCopiesLegacyAndAggregate() {
        let legacy = CardOwnership(variantID: "x", copiesCount: 2)
        XCTAssertEqual(legacy.copies(in: .appDefault, catalogLanguage: .appDefault), 2)
        let updated = legacy.applying(delta: 1, language: .japanese, catalogLanguage: .appDefault)
        XCTAssertEqual(updated.copiesCount, 3)
        XCTAssertEqual(updated.copies(in: .japanese, catalogLanguage: .appDefault), 1)
        XCTAssertEqual(updated.copies(in: .appDefault, catalogLanguage: .appDefault), 2)
    }

    func test_buildCollectionOwnershipSummary_aggregatesOwnedOnly() {
        let summary = BuildCollectionOwnershipSummaryUseCase().execute(ownerships: [
            CardOwnership(variantID: "a", copiesCount: 3),
            CardOwnership(variantID: "b", copiesCount: 0),
            CardOwnership(variantID: "c", copiesCount: 2)
        ])
        XCTAssertEqual(summary.ownedVariantsCount, 2)
        XCTAssertEqual(summary.totalOwnedCopiesCount, 5)
    }

    func test_buildExpansionOwnershipSummary_countsSlotsAndVariants() {
        let card = TestCardFactory.make(.init(id: "v1", name: "X", setCode: "sv10",
                                              collectorNumberFull: "001", collectorNumberNumerator: "001"))
        let set = CardSet(
            id: "sv10", code: "sv10", name: "Test", abbreviation: "TST",
            language: .english, recordsCount: 100, resourcePath: "", hash: "h",
            seriesID: "sv", sortOrder: 0
        )
        let metadata = BuildExpansionMetadataUseCase().execute(set: set, cards: [card])
        let summary = BuildExpansionOwnershipSummaryUseCase().execute(
            set: set, cards: [card], metadata: metadata,
            ownerships: [CardOwnership(variantID: "v1", copiesCount: 1)]
        )
        XCTAssertEqual(summary.ownedRegularSlotsCount, 1)
        XCTAssertEqual(summary.totalRegularSlotsCount, 1)
        XCTAssertEqual(summary.regularCompletionRatio, 1.0)

        let projected = [CardSummary(card: card)]
        XCTAssertEqual(BuildExpansionMetadataUseCase().execute(set: set, summaries: projected), metadata)
        XCTAssertEqual(
            BuildExpansionOwnershipSummaryUseCase().execute(set: set, ownedCards: projected, metadata: metadata),
            summary
        )
    }

    // Regression 2026-12-19: sets rendered `0 / 0` after a complete
    // download because metadata computed before the download (zero
    // slots, empty set hash) was trusted over the upstream count.
    func test_collectionSetSummary_totalNeverBelowUpstreamCardCount() {
        let set = CardSet(
            id: "sv10.5b_it-IT", code: "sv10.5b", name: "Luce Nera", abbreviation: "BLK",
            language: .appDefault, recordsCount: 86, totalCount: 172,
            symbolURL: "https://assets.tcgdex.net/univ/sv/sv10.5b/symbol.webp",
            seriesID: "sv", sortOrder: 0
        )
        let stale = ExpansionComputedMetadata(
            setID: set.id, setHash: "", regularSlotsCount: 0, masterVariantsCount: 0
        )
        XCTAssertEqual(CollectionSetSummary(cardSet: set, metadata: stale).totalCount, 172)
        XCTAssertEqual(CollectionSetSummary(cardSet: set).totalCount, 172)
    }

    func test_brandingCandidates_deriveEnglishLogoFromSymbol() {
        // TCGDex has no Italian logo for sv10.5b, only the universal
        // symbol; the English logo exists and must be tried first.
        let set = CardSet(
            id: "sv10.5b_it-IT", code: "sv10.5b", name: "Luce Nera", abbreviation: "BLK",
            language: .appDefault, recordsCount: 86, totalCount: 172,
            symbolURL: "https://assets.tcgdex.net/univ/sv/sv10.5b/symbol.webp",
            seriesID: "sv", sortOrder: 0
        )
        XCTAssertEqual(
            set.brandingURLCandidates.map(\.absoluteString),
            [
                "https://assets.tcgdex.net/it/sv/sv10.5b/logo.webp",
                "https://assets.tcgdex.net/en/sv/sv10.5b/logo.webp",
                "https://assets.tcgdex.net/univ/sv/sv10.5b/symbol.webp"
            ]
        )
    }

    // Regression 2026-12-19 (screenshot Mauro): Trainer Gallery /
    // Galarian Gallery subsets have no TCGDex branding asset in any
    // language or format; they must inherit the parent set's logo
    // after their own localised/English/symbol candidates.
    func test_brandingCandidates_trainerGalleryInheritsParentLogo() {
        let set = brandingSet(
            code: "swsh9tg", seriesID: "swsh",
            logo: "https://assets.tcgdex.net/en/swsh/swsh9tg/logo.png",
            symbol: "https://assets.tcgdex.net/univ/swsh/swsh9tg/symbol.png"
        )
        XCTAssertEqual(
            set.brandingURLCandidates.map(\.absoluteString),
            [
                "https://assets.tcgdex.net/it/swsh/swsh9tg/logo.webp",
                "https://assets.tcgdex.net/en/swsh/swsh9tg/logo.webp",
                "https://assets.tcgdex.net/univ/swsh/swsh9tg/symbol.webp",
                "https://assets.tcgdex.net/it/swsh/swsh9tg/logo.png",
                "https://assets.tcgdex.net/en/swsh/swsh9tg/logo.png",
                "https://assets.tcgdex.net/univ/swsh/swsh9tg/symbol.png",
                "https://assets.tcgdex.net/it/swsh/swsh9/logo.webp",
                "https://assets.tcgdex.net/en/swsh/swsh9/logo.webp",
                "https://assets.tcgdex.net/univ/swsh/swsh9/symbol.webp",
                "https://assets.tcgdex.net/it/swsh/swsh9/logo.png",
                "https://assets.tcgdex.net/en/swsh/swsh9/logo.png",
                "https://assets.tcgdex.net/univ/swsh/swsh9/symbol.png"
            ]
        )
    }

    func test_brandingCandidates_everySubsetMapsToItsParent() {
        let parents = [
            "swsh10tg": "swsh10", "swsh11tg": "swsh11", "swsh12tg": "swsh12",
            "swsh12.5gg": "swsh12.5", "cel25cc": "cel25",
            "swsh4.5sv": "swsh4.5", "30th-c": "30th"
        ]
        for (code, parent) in parents {
            let series = code == "30th-c" ? "me" : "swsh"
            let set = brandingSet(
                code: code, seriesID: series,
                logo: "https://assets.tcgdex.net/en/\(series)/\(code)/logo.webp",
                symbol: "https://assets.tcgdex.net/univ/\(series)/\(code)/symbol.webp"
            )
            let candidates = set.brandingURLCandidates.map(\.absoluteString)
            XCTAssertTrue(
                candidates.contains("https://assets.tcgdex.net/it/\(series)/\(parent)/logo.webp"),
                "\(code) must inherit \(parent) localised logo: \(candidates)"
            )
            XCTAssertTrue(
                candidates.contains("https://assets.tcgdex.net/it/\(series)/\(parent)/logo.png"),
                "\(code) must inherit \(parent) PNG logo: \(candidates)"
            )
        }
    }

    // `30th` branding exists only as PNG (webp 404 in every
    // language, PNG 200 it/en/fr/de/es/pt/univ, verified
    // 2026-12-19), under series `me` — also when a persisted
    // list-fallback mapping stored the wrong `30th` series segment.
    func test_brandingCandidates_30thUsesLocalisedPNGUnderMeSeries() {
        for storedLogo in [
            "https://assets.tcgdex.net/en/me/30th/logo.webp",
            "https://assets.tcgdex.net/en/30th/30th/logo.webp"
        ] {
            let set = brandingSet(
                code: "30th", seriesID: "me", logo: storedLogo,
                symbol: "https://assets.tcgdex.net/univ/me/30th/symbol.webp"
            )
            let candidates = set.brandingURLCandidates.map(\.absoluteString)
            XCTAssertEqual(candidates.first, "https://assets.tcgdex.net/it/me/30th/logo.webp")
            XCTAssertTrue(candidates.contains("https://assets.tcgdex.net/it/me/30th/logo.png"))
            XCTAssertLessThan(
                candidates.firstIndex(of: "https://assets.tcgdex.net/it/me/30th/logo.png") ?? .max,
                candidates.firstIndex(of: "https://assets.tcgdex.net/en/me/30th/logo.png") ?? .max
            )
            XCTAssertFalse(candidates.contains { $0.contains("/30th/30th/") })
        }
    }

    func test_brandingCandidates_dominioDeltaPrefersOwnItalianMarkOverGenericBranding() {
        for storedExtension in ["png", "webp"] {
            let set = brandingSet(
                code: "me06", seriesID: "me",
                logo: "https://assets.tcgdex.net/en/me/me06/logo.\(storedExtension)",
                symbol: "https://assets.tcgdex.net/univ/me/me06/symbol.\(storedExtension)"
            )
            let candidates = set.brandingURLCandidates
            XCTAssertGreaterThanOrEqual(candidates.count, 3)
            XCTAssertEqual(Array(candidates.prefix(2)).map(\.absoluteString), [
                "https://assets.tcgdex.net/it/me/me06/logo.webp",
                "https://assets.tcgdex.net/it/me/me06/logo.png"
            ])
            let officialLogo = candidates.dropFirst(2).first
            XCTAssertEqual(officialLogo?.host, "imgeucdn.gamespress.com")
            XCTAssertEqual(officialLogo?.lastPathComponent, "Pokemon_TCG_Mega_Evolution—Delta_Reign_Logo_IT.png")
            XCTAssertTrue(candidates.contains { $0.absoluteString == "https://assets.tcgdex.net/univ/me/me06/symbol.png" })
            XCTAssertEqual(candidates.last?.absoluteString, "https://assets.tcgdex.net/en/me/me01/logo.webp")
            XCTAssertEqual(Set(candidates).count, candidates.count)
        }
    }

    func test_brandingCandidates_dominioDeltaDoesNotUseItalianPublisherLogoInOtherLanguages() {
        let set = brandingSet(
            code: "me06", seriesID: "me", logo: "https://assets.tcgdex.net/en/me/me06/logo.png",
            symbol: nil, language: .english
        )
        XCTAssertFalse(set.brandingURLCandidates.contains { $0.host == "imgeucdn.gamespress.com" })
    }

    func test_brandingCandidates_completeSetGetsNoPNGOrParentTail() {
        let set = brandingSet(
            code: "sv10", seriesID: "sv",
            logo: "https://assets.tcgdex.net/it/sv/sv10/logo.webp",
            symbol: "https://assets.tcgdex.net/univ/sv/sv10/symbol.webp"
        )
        XCTAssertEqual(
            set.brandingURLCandidates.map(\.absoluteString),
            [
                "https://assets.tcgdex.net/it/sv/sv10/logo.webp",
                "https://assets.tcgdex.net/en/sv/sv10/logo.webp",
                "https://assets.tcgdex.net/univ/sv/sv10/symbol.webp"
            ]
        )
        let other = brandingSet(
            code: "one", seriesID: "test",
            logo: "https://example.com/logo.png", symbol: "https://example.com/symbol.png"
        )
        XCTAssertEqual(
            other.brandingURLCandidates.map(\.absoluteString),
            ["https://example.com/logo.png", "https://example.com/symbol.png"]
        )
    }

    private func brandingSet(
        code: String, seriesID: String, logo: String?, symbol: String?, language: CardLanguage = .appDefault
    ) -> CardSet {
        CardSet(
            id: code, code: code, name: code, abbreviation: code,
            language: language, recordsCount: 1, totalCount: 1,
            logoURL: logo, symbolURL: symbol, seriesID: seriesID, sortOrder: 0
        )
    }
}
