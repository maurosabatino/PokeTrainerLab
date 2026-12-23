import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

@MainActor
@Suite(.serialized)
final class CardPrintingPresentationTests {
    @Test
    func testSpecialIllustrationKeepsRarityPrimaryEvenWithHoloFinish() {
        let card = printing(number: "138", rarity: "Rara illustrazione speciale", foil: "holo")
        let rarity = String(localized: "printing.presentation.rarity.specialIllustration")
        #expect((CardPrintingPresentation.rarityLabel(for: card)) == rarity)
        #expect((CardPrintingPresentation.railSubtitle(for: card, among: [card])) == rarity)
        #expect((CardPrintingPresentation.finishLabel(for: card)) == String(localized: "printing.presentation.finish.holographic"))
        #expect(!(CardPrintingPresentation.railTitle(for: card, among: [card]).localizedCaseInsensitiveContains("holo")))
    }

    @Test
    func testThirtyAnniversaryStandardPrintHasStampedHoloDescriptionWithoutAnotherPrinting() {
        let card = printing(number: "001", set: "30th", rarity: "Common", foil: "normal+stamp-30th-anniversary")
        let expected = [
            String(localized: "printing.presentation.finish.holographic"),
            String(localized: "printing.presentation.finish.anniversaryStamp")
        ].joined(separator: " · ")
        #expect((CardPrintingPresentation.finishLabel(for: card)) == expected)
        #expect((CardPrintingPresentation.railSubtitle(for: card, among: [card])) == (CardPrintingPresentation.rarityLabel(for: card)))
        #expect(!(expected.contains("normal+stamp")))
    }

    @Test
    func testRegularAndReverseKeepUniqueSameNumberQualifiers() {
        let regular = printing(number: "007", rarity: "Common", foil: nil)
        let reverse = printing(number: "007", rarity: "Common", foil: "reverse", suffix: "__reverse")
        let choices = [regular, reverse]
        #expect((CardPrintingPresentation.finishLabel(for: regular)) == nil)
        #expect((CardPrintingPresentation.railSubtitle(for: regular, among: choices)) == String(localized: "my_collection.filter.finish.regular"))
        #expect((CardPrintingPresentation.railSubtitle(for: reverse, among: choices)) == String(localized: "my_collection.filter.finish.reverse"))
        #expect((CardPrintingPresentation.identifier(for: regular)) == (CardPrintingPresentation.identifier(for: reverse)))
    }

    @Test
    func testNamedParallelFinishesHaveDistinctLabels() {
        let ball = printing(number: "105", set: "me02.5", rarity: "Rare",
                            foil: "reverse+foil-duskball", suffix: "__reverse+foil-duskball")
        let energy = printing(number: "105", set: "me02.5", rarity: "Rare",
                              foil: "reverse+foil-energy", suffix: "__reverse+foil-energy")
        let choices = [ball, energy]
        #expect(CardPrintingPresentation.railSubtitle(for: ball, among: choices)?.contains("Dusk Ball") == true)
        #expect(CardPrintingPresentation.railSubtitle(for: energy, among: choices)?.contains(String(localized: "card_type_energy")) == true)
    }

    @Test
    func testUnknownRawFinishStaysOutOfLabelsAndAmbiguousAliasesStayDistinct() {
        let standard = printing(number: "008", rarity: "Unknown", foil: "supplier-legacy-unknown")
        let first = printing(number: "008", rarity: "Unknown", foil: "normal+stamp-private-sample", suffix: "__a")
        let second = printing(number: "008", rarity: "Unknown", foil: "normal+stamp-other-sample", suffix: "__b")
        #expect((CardPrintingPresentation.rarityLabel(for: standard)) == nil)
        #expect((CardPrintingPresentation.finishLabel(for: standard)) == nil)
        let choices = [standard, first, second]
        let one = CardPrintingPresentation.railTitle(for: first, among: choices)
        let two = CardPrintingPresentation.railTitle(for: second, among: choices)
        #expect(one != two)
        #expect(!(one.contains("private-sample")))
        #expect(!(two.contains("other-sample")))
    }

    @Test
    func testAnniversaryStampDoesNotPromoteUnknownSetOrNonPrimaryVariant() {
        let notMainSet = printing(number: "001", set: "30th-c", rarity: "Common", foil: "normal+stamp-30th-anniversary")
        let otherPrinting = printing(
            number: "001", set: "30th", rarity: "Common", foil: "normal+stamp-30th-anniversary", suffix: "__alternate"
        )
        for card in [notMainSet, otherPrinting] {
            let finish = CardPrintingPresentation.finishLabel(for: card)
            #expect(finish?.contains(String(localized: "my_collection.filter.finish.regular")) == true)
            #expect(!(finish?.contains(String(localized: "printing.presentation.finish.holographic")) == true))
        }
    }

    private func printing(number: String, set: String = "me06", rarity: String, foil: String?, suffix: String = "") -> PokemonCard {
        let id = "\(set)-\(number)_it-IT\(suffix)"
        return PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: "demo", deckLimitID: "demo", localizedNameKey: "demo"
            ),
            name: "Carta demo", cardType: .pokemon, language: .appDefault,
            setCode: set, setAbbreviation: set == "me06" ? "DLR" : "30C",
            collectorNumber: CollectorNumber(
                full: "\(number)/128", numerator: number, denominator: "128", numeric: Int(number)
            ),
            rarity: CardRarity(designation: rarity), foil: foil.map { CardFoil(type: $0) },
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil)
        )
    }
}
