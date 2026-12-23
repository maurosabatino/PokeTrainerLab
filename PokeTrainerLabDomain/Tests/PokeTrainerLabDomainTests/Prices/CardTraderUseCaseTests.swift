import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class CardTraderUseCaseTests {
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

    @Test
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
        #expect((quote.minimumZeroPriceEUR) == 45.0)
        #expect((quote.totalOfferCount) == 5)
        #expect((quote.zeroOfferCount) == 4)
        #expect((quote.zeroOffers.map(\.priceCents)) == [4500, 4998])
    }

    @Test
    func testConditionPreferenceAnyAcceptsUnknownCondition() {
        let quote = BuildCardTraderQuoteUseCase().execute(
            request: request(condition: .any),
            offers: [offer(cents: 1000, condition: nil)],
            fetchedAt: Date()
        )
        #expect((quote.minimumZeroPriceEUR) == 10.0)
    }

    @Test
    func testConditionRankToleratesLabelVariants() {
        #expect((CardTraderConditionPreference.rank(ofRawCondition: "near_mint")) == 5)
        #expect((CardTraderConditionPreference.rank(ofRawCondition: "NM")) == 5)
        #expect((CardTraderConditionPreference.rank(ofRawCondition: "Mint")) == 6)
        #expect((CardTraderConditionPreference.rank(ofRawCondition: "???")) == 0)
        #expect(!(CardTraderConditionPreference.nearMintOrBetter.accepts(rawCondition: nil)))
    }

    @Test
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
        #expect((cost.coveredTotalEUR) == 50.0)
        #expect((cost.unpricedLineCount) == 1)
        #expect((cost.partiallyCoveredLineCount) == 0)
        #expect(cost.lines[0].isFullyCovered)
    }

    @Test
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
        #expect((cost.coveredTotalEUR) == 10.0)
        #expect((cost.partiallyCoveredLineCount) == 1)
        #expect((cost.lines[0].coveredCopies) == 1)
        #expect(!(cost.lines[0].isFullyCovered))
    }

    @Test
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
        #expect((alerts.count) == 1)
        #expect((alerts.first?.priceEUR) == 44.0)

        var notified = item
        notified.lastNotifiedCardTraderPriceEUR = 44
        #expect(evaluator.notifiableAlerts(items: [notified], quotesByVariantID: ["v1": quote])
            .isEmpty)
    }

    // Regression: a zero-priced Zero offer is "no price", never the
    // minimum and never below threshold.
    @Test
    func testZeroPricedOffersAreNoPrice() {
        #expect((offer(cents: 0).priceEUR) == nil)
        #expect((offer(cents: -100).priceEUR) == nil)

        let quote = BuildCardTraderQuoteUseCase().execute(
            request: request(),
            offers: [offer(cents: 0), offer(cents: 4963, seller: "real")],
            fetchedAt: Date(timeIntervalSince1970: 4_000)
        )
        #expect((quote.minimumZeroPriceEUR) == 49.63)
        #expect((quote.zeroOffers.map(\.priceCents)) == [4963])
        #expect((quote.cheapestZeroOffer?.sellerUsername) == "real")

        let zeroOnly = BuildCardTraderQuoteUseCase().execute(
            request: request(), offers: [offer(cents: 0)],
            fetchedAt: Date(timeIntervalSince1970: 4_000)
        )
        #expect((zeroOnly.minimumZeroPriceEUR) == nil)
        #expect((zeroOnly.cheapestZeroOffer) == nil)
    }

    @Test
    func testCachedQuoteWithZeroOfferFirstStillFindsRealMinimum() {
        // A quote decoded from the device cache bypasses the builder,
        // so the minimum must scan past a stored zero-priced offer.
        let cached = CardTraderQuote(
            blueprintID: 42, languageCode: "it", condition: .nearMintOrBetter,
            zeroOffers: [offer(cents: 0), offer(cents: 4963, seller: "real")],
            totalOfferCount: 2, zeroOfferCount: 2,
            fetchedAt: Date(timeIntervalSince1970: 4_000), isFromDeviceCache: true
        )
        #expect((cached.minimumZeroPriceEUR) == 49.63)
        #expect((cached.cheapestZeroOffer?.sellerUsername) == "real")

        let item = PriceWatchItem(
            variantID: "v1", cardName: "Gengar ex", setCode: "sv",
            collectorNumber: "154", language: .appDefault,
            hasStoredPricingSource: true, thresholdEUR: 46
        )
        let evaluator = EvaluateCardTraderWatchUseCase()
        #expect(evaluator.execute(
            items: [item], quotesByVariantID: ["v1": cached]
        ).isEmpty)
        #expect(evaluator.notifiableAlerts(
            items: [item], quotesByVariantID: ["v1": cached]
        ).isEmpty)
    }

    @Test
    func testZeroOnlyQuoteNeverAlertsAndDeckCostStaysUnpriced() {
        let zeroOnly = CardTraderQuote(
            blueprintID: 42, languageCode: "it", condition: .nearMintOrBetter,
            zeroOffers: [offer(cents: 0)], totalOfferCount: 1, zeroOfferCount: 1,
            fetchedAt: Date(), isFromDeviceCache: true
        )
        let item = PriceWatchItem(
            variantID: "v1", cardName: "Gengar ex", setCode: "sv",
            collectorNumber: "154", language: .appDefault,
            hasStoredPricingSource: true, thresholdEUR: 46
        )
        #expect(EvaluateCardTraderWatchUseCase().notifiableAlerts(
            items: [item], quotesByVariantID: ["v1": zeroOnly]
        ).isEmpty)

        let cost = ComputeCardTraderDeckCostUseCase().execute(lines: [
            CardTraderDeckCostLineInput(
                deckLimitID: "x", name: "Card", missingCopies: 1, quote: zeroOnly
            )
        ])
        #expect((cost.unpricedLineCount) == 1)
        #expect((cost.coveredTotalEUR) == 0)
        #expect((cost.lines[0].minimumUnitPriceEUR) == nil)
        #expect((cost.lines[0].coveredCostEUR) == nil)
    }

    // Marketplace preferences gate per catalog: CardTrader off for
    // the international catalog silences the Zero alert and its
    // notification; a Japanese watch keeps its own catalog.
    @Test
    func testCardTraderDisabledForCatalogNeverAlertsOrNotifies() {
        let quote = BuildCardTraderQuoteUseCase().execute(
            request: request(), offers: [offer(cents: 4400)], fetchedAt: Date()
        )
        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardTrader, in: .international)
        let evaluator = EvaluateCardTraderWatchUseCase()
        let international = PriceWatchItem(
            variantID: "v1", cardName: "Gengar ex", setCode: "sv",
            collectorNumber: "154", language: .appDefault,
            hasStoredPricingSource: true, thresholdEUR: 46
        )
        #expect(evaluator.execute(
            items: [international], quotesByVariantID: ["v1": quote],
            preferences: preferences
        ).isEmpty)
        #expect(evaluator.notifiableAlerts(
            items: [international], quotesByVariantID: ["v1": quote],
            preferences: preferences
        ).isEmpty)
        let japanese = PriceWatchItem(
            variantID: "v1", cardName: "Gengar ex", setCode: "sv",
            collectorNumber: "154", language: .japanese,
            hasStoredPricingSource: true, thresholdEUR: 46
        )
        #expect((evaluator.notifiableAlerts(
            items: [japanese], quotesByVariantID: ["v1": quote],
            preferences: preferences
        ).count) == 1)
    }

    @Test
    func testLegacyZeroCardTraderLastNotifiedDoesNotSuppressRealAlert() {
        var item = PriceWatchItem(
            variantID: "v1", cardName: "Gengar ex", setCode: "sv",
            collectorNumber: "154", language: .appDefault,
            hasStoredPricingSource: true, thresholdEUR: 46
        )
        item.lastNotifiedCardTraderPriceEUR = 0
        let quote = BuildCardTraderQuoteUseCase().execute(
            request: request(), offers: [offer(cents: 4400)], fetchedAt: Date()
        )
        #expect((EvaluateCardTraderWatchUseCase().notifiableAlerts(
            items: [item], quotesByVariantID: ["v1": quote]
        ).map(\.priceEUR)) == [44])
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

    @Test
    func testMatcherPicksUniqueNameNumberSetMatch() {
        let matcher = MatchCardTraderBlueprintUseCase()
        let shortlist = matcher.candidateExpansions(
            for: reference, expansions: expansions
        )
        #expect((shortlist.map(\.id)) == [7])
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
        #expect(resolution == .automatic(blueprintID: 100, usedCollectorNumber: true))
    }

    @Test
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
            Issue.record(Comment(rawValue: "expected ambiguous, got \(resolution)"))
            return
        }
        #expect((candidates.map(\.blueprint.id)) == [100, 101])
    }

    @Test
    func testMatcherNotFoundWithoutSetOrNameMatch() {
        let matcher = MatchCardTraderBlueprintUseCase()
        let unknownSet = CardTraderCardReference(
            variantID: "v2", name: "Gengar ex", setCode: "zzz",
            setAbbreviation: "ZZZ", setName: "Nowhere", collectorNumber: "1"
        )
        #expect(matcher.candidateExpansions(for: unknownSet, expansions: expansions).isEmpty)
        let resolution = matcher.execute(
            reference: reference, expansions: [expansions[0]],
            blueprints: [
                CardTraderBlueprint(
                    id: 100, name: "Alakazam ex", expansionID: 7,
                    collectorNumber: "154", version: nil
                )
            ]
        )
        #expect(resolution == .notFound)
    }

    @Test
    func testNormalizationFoldsDiacriticsAndNumbers() {
        #expect((MatchCardTraderBlueprintUseCase.normalize("Pokémon  Mr. Mime")) == "pokemon mr mime")
        #expect((MatchCardTraderBlueprintUseCase.normalizeCollectorNumber("015/198")) == "15")
        #expect((MatchCardTraderBlueprintUseCase.normalizeCollectorNumber("TG05")) == "tg5")
    }
}
