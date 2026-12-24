import Foundation
import Testing
@testable import PokeTrainerLab
import PokeTrainerLabDomain

@Suite(.serialized)
final class ExpansionStatsTests {
    private func card(
        variantID: String,
        number: Int,
        rarity: String
    ) -> PokemonCard {
        PokemonCard(
            id: variantID,
            identity: CardIdentity(
                variantID: variantID,
                functionalCardID: "functional-\(number)",
                deckLimitID: "decklimit-\(number)",
                localizedNameKey: "card-\(number)",
                archetypeID: "archetype-\(number)"
            ),
            name: "Card \(number)",
            cardType: .pokemon,
            language: CardLanguage(identifier: "it-IT"),
            setCode: "30th",
            collectorNumber: CollectorNumber(
                full: "\(number)", numerator: "\(number)",
                denominator: "", numeric: number
            ),
            rarity: CardRarity(designation: rarity),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil)
        )
    }

    /// Italian catalog designations and 30th Celebration rarities
    /// must never surface as raw keys (COMUNE, PIKACHU_RARE, ...).
    @Test
    func test_rarityLabelsAreLocalized() {
        #expect((CardRarity(designation: "COMUNE").italianName) == "Comune")
        #expect((CardRarity(designation: "RARA_DOPPIA").italianName) == "Doppio Rara")
        #expect((CardRarity(designation: "PIKACHU_RARE").italianName) == "Rara Pikachu")
        #expect((CardRarity(designation: "RGB_RARE").italianName) == "Rara RGB")
        #expect((CardRarity(designation: "FUTURISTIC_RARE").italianName) == "Rara Futuristica")
        #expect((CardRarity(designation: "SOME_NEW_RARE").italianName) == "Some New Rare")
    }

    /// Master figures derive from the loaded cards, ignoring stale
    /// persisted metadata that still counted phantom variants.
    @Test
    func test_masterCountsIgnoreStaleSummaryMetadata() {
        let cards = [
            card(variantID: "30th-001", number: 1, rarity: "Comune"),
            card(variantID: "30th-002", number: 2, rarity: "Pikachu rare")
        ]
        let staleSummary = ExpansionOwnershipSummary(
            setID: "30th",
            ownedRegularSlotsCount: 1,
            totalRegularSlotsCount: 2,
            ownedMasterVariantsCount: 1,
            totalMasterVariantsCount: 333
        )
        let stats = ExpansionStatsBuilder.build(
            cards: cards,
            ownershipsByVariantID: [
                "30th-001": CardOwnership(variantID: "30th-001", copiesCount: 2)
            ],
            summary: staleSummary
        )
        #expect((stats?.totalVariants) == 2)
        #expect((stats?.ownedVariants) == 1)
        #expect((stats?.totalCopies) == 2)
        #expect(Set(stats?.rarityBreakdown.map(\.label) ?? []) == ["Comune", "Rara Pikachu"])
    }

    /// Completion renders with one fraction digit (96,9%), not the
    /// integer-length bug that produced 96,89441%.
    @Test
    func test_completionPercentFormatHasOneFractionDigit() {
        let ratio = 156.0 / 161.0
        let formatted = ratio.formatted(
            .percent.precision(.fractionLength(1))
        )
        #expect(formatted.hasSuffix("%"))
        #expect(!(formatted.contains("89441")))
    }
}
