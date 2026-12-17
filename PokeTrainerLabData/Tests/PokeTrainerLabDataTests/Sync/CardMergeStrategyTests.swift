import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class CardMergeStrategyTests: XCTestCase {
    private let strategy = LocalizedFallbackCardMergeStrategy()

    func test_merge_primaryWithoutRulesUsesFallbackRules() {
        let fallbackRules: [CardRuleBlock] = [
            .attack(CardAttack(name: "Fallback Attack", text: "Fallback text"))
        ]
        let primary = makeCard(CardFixture(language: .init(identifier: "it-IT"), rules: []))
        let fallback = makeCard(CardFixture(language: .english, rules: fallbackRules))

        let merged = strategy.merge(primary: primary, fallback: fallback)

        XCTAssertEqual(merged.rules, fallbackRules)
    }

    func test_merge_primaryWithRulesKeepsPrimaryRules() {
        let primaryRules: [CardRuleBlock] = [
            .attack(CardAttack(name: "Attacco Primario", text: "Testo IT"))
        ]
        let fallbackRules: [CardRuleBlock] = [
            .attack(CardAttack(name: "Fallback Attack", text: "Fallback text"))
        ]
        let primary = makeCard(CardFixture(language: .init(identifier: "it-IT"), rules: primaryRules))
        let fallback = makeCard(CardFixture(language: .english, rules: fallbackRules))

        let merged = strategy.merge(primary: primary, fallback: fallback)

        XCTAssertEqual(merged.rules, primaryRules)
    }

    func test_merge_nilFallbackReturnsPrimary() {
        let primary = makeCard(CardFixture(
            language: .init(identifier: "it-IT"),
            rules: [.textBox(CardTextBox(kind: "effect", text: "Primary"))]
        ))

        let merged = strategy.merge(primary: primary, fallback: nil)

        XCTAssertEqual(merged, primary)
    }

    func test_merge_primaryNilDetailsUsesFallbackDetails() {
        let fallbackPokemonDetails = PokemonDetails(stage: "Basic", hp: 70, types: [.grass], retreatCost: 1)
        let fallbackTrainerDetails = TrainerDetails(subtype: .item, rawSubtype: "Item")
        let fallbackEnergyDetails = EnergyDetails(kind: .special)
        let primary = makeCard(CardFixture(
            language: .init(identifier: "it-IT"),
            pokemonDetails: nil,
            trainerDetails: nil,
            energyDetails: nil
        ))
        let fallback = makeCard(CardFixture(
            language: .english,
            pokemonDetails: fallbackPokemonDetails,
            trainerDetails: fallbackTrainerDetails,
            energyDetails: fallbackEnergyDetails
        ))

        let merged = strategy.merge(primary: primary, fallback: fallback)

        XCTAssertEqual(merged.pokemonDetails, fallbackPokemonDetails)
        XCTAssertEqual(merged.trainerDetails, fallbackTrainerDetails)
        XCTAssertEqual(merged.energyDetails, fallbackEnergyDetails)
    }

    func test_merge_preservesPrimaryIdentityNameLanguageAndCollectorNumber() {
        let primary = makeCard(CardFixture(
            language: .init(identifier: "it-IT"),
            name: "Nome Italiano",
            collectorNumber: CollectorNumber(full: "007/100", numerator: "007", denominator: "100", numeric: 7),
            rules: []
        ))
        let fallback = makeCard(CardFixture(
            language: .english,
            name: "English Name",
            collectorNumber: CollectorNumber(full: "999/999", numerator: "999", denominator: "999", numeric: 999),
            rules: [.textBox(CardTextBox(kind: "effect", text: "Fallback"))]
        ))

        let merged = strategy.merge(primary: primary, fallback: fallback)

        XCTAssertEqual(merged.id, primary.id)
        XCTAssertEqual(merged.identity, primary.identity)
        XCTAssertEqual(merged.name, primary.name)
        XCTAssertEqual(merged.language, primary.language)
        XCTAssertEqual(merged.setCode, primary.setCode)
        XCTAssertEqual(merged.setAbbreviation, primary.setAbbreviation)
        XCTAssertEqual(merged.collectorNumber, primary.collectorNumber)
        XCTAssertEqual(merged.rarity, primary.rarity)
        XCTAssertEqual(merged.images, primary.images)
    }

    func test_merge_fillsDexIDsFromFallbackWhenPrimaryLacksThem() {
        let primary = makeCard(CardFixture(
            language: .init(identifier: "it-IT"),
            pokemonDetails: PokemonDetails(stage: "Basic", hp: 60, types: [.lightning])
        ))
        let fallback = makeCard(CardFixture(
            language: .english,
            pokemonDetails: PokemonDetails(stage: "Basic", hp: 60, types: [.lightning], dexIDs: [25])
        ))

        let merged = strategy.merge(primary: primary, fallback: fallback)

        XCTAssertEqual(merged.pokemonDetails?.dexIDs, [25])
        XCTAssertEqual(merged.pokemonDetails?.hp, 60)
    }

    func test_noMergeStrategyReturnsPrimary() {
        let primary = makeCard(CardFixture(language: .init(identifier: "it-IT"), rules: []))
        let fallback = makeCard(CardFixture(
            language: .english,
            rules: [.textBox(CardTextBox(kind: "effect", text: "Fallback"))]
        ))

        let merged = NoCardMergeStrategy().merge(primary: primary, fallback: fallback)

        XCTAssertEqual(merged, primary)
    }

    private struct CardFixture {
        let language: CardLanguage
        var name: String = "Test Card"
        var collectorNumber = CollectorNumber(full: "001/100", numerator: "001", denominator: "100", numeric: 1)
        var rules: [CardRuleBlock] = []
        var pokemonDetails: PokemonDetails? = PokemonDetails(stage: "Basic", hp: 60, types: [.grass])
        var trainerDetails: TrainerDetails?
        var energyDetails: EnergyDetails?
    }

    private func makeCard(_ fixture: CardFixture) -> PokemonCard {
        let language = fixture.language
        let name = fixture.name
        let collectorNumber = fixture.collectorNumber
        let rules = fixture.rules
        let pokemonDetails = fixture.pokemonDetails
        let trainerDetails = fixture.trainerDetails
        let energyDetails = fixture.energyDetails
        let identity = CardIdentity(
            variantID: "sv10-001_\(language.identifier)",
            functionalCardID: "func_test_card",
            deckLimitID: "deck_test_card",
            localizedNameKey: "loc_test_card"
        )
        return PokemonCard(
            id: identity.variantID,
            identity: identity,
            name: name,
            cardType: .pokemon,
            language: language,
            setCode: "sv10",
            setAbbreviation: "DRI",
            setIcon: "icon",
            regulationMark: "G",
            collectorNumber: collectorNumber,
            rarity: CardRarity(designation: "Rare"),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: URL(string: "https://example.com/\(language.identifier).webp")),
            pokemonDetails: pokemonDetails,
            trainerDetails: trainerDetails,
            energyDetails: energyDetails,
            rules: rules
        )
    }
}
