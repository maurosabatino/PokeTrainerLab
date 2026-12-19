import XCTest
@testable import PokeTrainerLabDomain

final class CardTraderUseCaseTests: XCTestCase {
    private func offer(
        cents: Int, currency: String = "EUR", quantity: Int = 1,
        condition: String? = "Near Mint", zero: Bool = true,
        seller: String = "seller"
    ) -> CardTraderOffer {
        CardTraderOffer(
            blueprintID: 42, priceCents: cents, currencyCode: currency,
            quantity: quantity, rawCondition: condition, rawLanguage: "it",
            sellerUsername: seller, isZeroEligible: zero
        )
    }

    private func request(
        condition: CardTraderConditionPreference = .nearMintOrBetter
    ) -> CardTraderQuoteRequest {
        CardTraderQuoteRequest(blueprintID: 42, languageCode: "it", condition: condition)
    }

    func testZeroMinimumIgnoresNonZeroWorseConditionAndOtherCurrencies() {
        let quote = BuildCardTraderQuoteUseCase().execute(
            request: request(),
            offers: [
                offer(cents: 3000, zero: false),
                offer(cents: 2500, condition: "Played"),
                offer(cents: 2000, currency: "USD"),
                offer(cents: 4500),
                offer(cents: 4998, seller: "other")
            ],
            fetchedAt: Date(timeIntervalSince1970: 1_000)
        )
        XCTAssertEqual(quote.minimumZeroPriceEUR, 45.0)
        XCTAssertEqual(quote.totalOfferCount, 5)
        XCTAssertEqual(quote.zeroOfferCount, 4)
        XCTAssertEqual(quote.zeroOffers.map(\.priceCents), [4500, 4998])
    }

    func testConditionPreferenceAnyAcceptsUnknownCondition() {
        let quote = BuildCardTraderQuoteUseCase().execute(
            request: request(condition: .any),
            offers: [offer(cents: 1000, condition: nil)],
            fetchedAt: Date()
        )
        XCTAssertEqual(quote.minimumZeroPriceEUR, 10.0)
    }

    func testConditionRankToleratesLabelVariants() {
        XCTAssertEqual(CardTraderConditionPreference.rank(ofRawCondition: "near_mint"), 5)
        XCTAssertEqual(CardTraderConditionPreference.rank(ofRawCondition: "NM"), 5)
        XCTAssertEqual(CardTraderConditionPreference.rank(ofRawCondition: "Mint"), 6)
        XCTAssertEqual(CardTraderConditionPreference.rank(ofRawCondition: "???"), 0)
        XCTAssertFalse(
            CardTraderConditionPreference.nearMintOrBetter.accepts(rawCondition: nil)
        )
    }

    func testDeckCostBuysCheapestFirstAcrossQuantities() {
        let quote = BuildCardTraderQuoteUseCase().execute(
            request: request(),
            offers: [
                offer(cents: 1000, quantity: 2, seller: "a"),
                offer(cents: 1500, quantity: 5, seller: "b")
            ],
            fetchedAt: Date(timeIntervalSince1970: 2_000)
        )
        let cost = ComputeCardTraderDeckCostUseCase().execute(lines: [
            CardTraderDeckCostLineInput(
                deckLimitID: "x", name: "Card", missingCopies: 4, quote: quote
            ),
            CardTraderDeckCostLineInput(
                deckLimitID: "y", name: "Unknown", missingCopies: 1, quote: nil
            )
        ])
        // 2 x 10 + 2 x 15 = 50; the unpriced line stays out of the total.
        XCTAssertEqual(cost.coveredTotalEUR, 50.0)
        XCTAssertEqual(cost.unpricedLineCount, 1)
        XCTAssertEqual(cost.partiallyCoveredLineCount, 0)
        XCTAssertTrue(cost.lines[0].isFullyCovered)
    }

    func testDeckCostDeclaresPartialZeroStock() {
        let quote = BuildCardTraderQuoteUseCase().execute(
            request: request(),
            offers: [offer(cents: 1000, quantity: 1)],
            fetchedAt: Date()
        )
        let cost = ComputeCardTraderDeckCostUseCase().execute(lines: [
            CardTraderDeckCostLineInput(
                deckLimitID: "x", name: "Card", missingCopies: 3, quote: quote
            )
        ])
        XCTAssertEqual(cost.coveredTotalEUR, 10.0)
        XCTAssertEqual(cost.partiallyCoveredLineCount, 1)
        XCTAssertEqual(cost.lines[0].coveredCopies, 1)
        XCTAssertFalse(cost.lines[0].isFullyCovered)
    }

    func testWatchAlertsAreSeparateFromCardmarketNotificationState() {
        let item = PriceWatchItem(
            variantID: "v1", cardName: "Gengar ex", setCode: "sv",
            collectorNumber: "154", language: .appDefault,
            hasStoredPricingSource: true, thresholdEUR: 45,
            lastNotifiedPriceEUR: 44, lastNotifiedCardTraderPriceEUR: nil
        )
        let quote = BuildCardTraderQuoteUseCase().execute(
            request: request(),
            offers: [offer(cents: 4400)],
            fetchedAt: Date(timeIntervalSince1970: 3_000)
        )
        let evaluator = EvaluateCardTraderWatchUseCase()
        let alerts = evaluator.notifiableAlerts(
            items: [item], quotesByVariantID: ["v1": quote]
        )
        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(alerts.first?.priceEUR, 44.0)

        var notified = item
        notified.lastNotifiedCardTraderPriceEUR = 44
        XCTAssertTrue(
            evaluator.notifiableAlerts(items: [notified], quotesByVariantID: ["v1": quote])
                .isEmpty
        )
    }

    // MARK: - Blueprint matching

    private var reference: CardTraderCardReference {
        CardTraderCardReference(
            variantID: "v1", name: "Gengar ex", setCode: "sv03.5",
            setAbbreviation: "MEW", setName: "151", collectorNumber: "154"
        )
    }

    private var expansions: [CardTraderExpansion] {
        [
            CardTraderExpansion(id: 7, name: "151", code: "MEW"),
            CardTraderExpansion(id: 8, name: "Paldea Evolved", code: "PAL")
        ]
    }

    func testMatcherPicksUniqueNameNumberSetMatch() {
        let matcher = MatchCardTraderBlueprintUseCase()
        let shortlist = matcher.candidateExpansions(
            for: reference, expansions: expansions
        )
        XCTAssertEqual(shortlist.map(\.id), [7])
        let resolution = matcher.execute(
            reference: reference, expansions: shortlist,
            blueprints: [
                CardTraderBlueprint(
                    id: 100, name: "Gengar ex", expansionID: 7,
                    collectorNumber: "154/165", version: nil
                ),
                CardTraderBlueprint(
                    id: 101, name: "Gengar ex", expansionID: 7,
                    collectorNumber: "193", version: nil
                )
            ]
        )
        XCTAssertEqual(
            resolution, .automatic(blueprintID: 100, usedCollectorNumber: true)
        )
    }

    func testMatcherReportsAmbiguousVariantsInsteadOfGuessing() {
        let resolution = MatchCardTraderBlueprintUseCase().execute(
            reference: reference, expansions: [expansions[0]],
            blueprints: [
                CardTraderBlueprint(
                    id: 100, name: "Gengar ex", expansionID: 7,
                    collectorNumber: "154", version: "Normal"
                ),
                CardTraderBlueprint(
                    id: 101, name: "Gengar ex", expansionID: 7,
                    collectorNumber: "154", version: "Reverse Holo"
                )
            ]
        )
        guard case .ambiguous(let candidates) = resolution else {
            return XCTFail("expected ambiguous, got \(resolution)")
        }
        XCTAssertEqual(candidates.map(\.blueprint.id), [100, 101])
    }

    func testMatcherNotFoundWithoutSetOrNameMatch() {
        let matcher = MatchCardTraderBlueprintUseCase()
        let unknownSet = CardTraderCardReference(
            variantID: "v2", name: "Gengar ex", setCode: "zzz",
            setAbbreviation: "ZZZ", setName: "Nowhere", collectorNumber: "1"
        )
        XCTAssertTrue(
            matcher.candidateExpansions(for: unknownSet, expansions: expansions).isEmpty
        )
        let resolution = matcher.execute(
            reference: reference, expansions: [expansions[0]],
            blueprints: [
                CardTraderBlueprint(
                    id: 100, name: "Alakazam ex", expansionID: 7,
                    collectorNumber: "154", version: nil
                )
            ]
        )
        XCTAssertEqual(resolution, .notFound)
    }

    func testNormalizationFoldsDiacriticsAndNumbers() {
        XCTAssertEqual(
            MatchCardTraderBlueprintUseCase.normalize("Pokémon  Mr. Mime"),
            "pokemon mr mime"
        )
        XCTAssertEqual(
            MatchCardTraderBlueprintUseCase.normalizeCollectorNumber("015/198"), "15"
        )
        XCTAssertEqual(
            MatchCardTraderBlueprintUseCase.normalizeCollectorNumber("TG05"), "tg5"
        )
    }
}
