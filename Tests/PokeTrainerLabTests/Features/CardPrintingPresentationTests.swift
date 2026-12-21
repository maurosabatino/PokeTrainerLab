import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class CardPrintingPresentationTests: XCTestCase {
    func testSpecialIllustrationKeepsRarityPrimaryEvenWithHoloFinish() {
        let card = printing(number: "138", rarity: "Rara illustrazione speciale", foil: "holo")
        let rarity = String(localized: "printing.presentation.rarity.specialIllustration")
        XCTAssertEqual(CardPrintingPresentation.rarityLabel(for: card), rarity)
        XCTAssertEqual(CardPrintingPresentation.railSubtitle(for: card, among: [card]), rarity)
        XCTAssertEqual(
            CardPrintingPresentation.finishLabel(for: card),
            String(localized: "printing.presentation.finish.holographic")
        )
        XCTAssertFalse(CardPrintingPresentation.railTitle(for: card, among: [card]).localizedCaseInsensitiveContains("holo"))
    }

    func testThirtyAnniversaryStandardPrintHasStampedHoloDescriptionWithoutAnotherPrinting() {
        let card = printing(number: "001", set: "30th", rarity: "Common", foil: "normal+stamp-30th-anniversary")
        let expected = [
            String(localized: "printing.presentation.finish.holographic"),
            String(localized: "printing.presentation.finish.anniversaryStamp")
        ].joined(separator: " · ")
        XCTAssertEqual(CardPrintingPresentation.finishLabel(for: card), expected)
        XCTAssertEqual(CardPrintingPresentation.railSubtitle(for: card, among: [card]), CardPrintingPresentation.rarityLabel(for: card))
        XCTAssertFalse(expected.contains("normal+stamp"))
    }

    func testRegularAndReverseKeepUniqueSameNumberQualifiers() {
        let regular = printing(number: "007", rarity: "Common", foil: nil)
        let reverse = printing(number: "007", rarity: "Common", foil: "reverse", suffix: "__reverse")
        let choices = [regular, reverse]
        XCTAssertNil(CardPrintingPresentation.finishLabel(for: regular))
        XCTAssertEqual(
            CardPrintingPresentation.railSubtitle(for: regular, among: choices),
            String(localized: "my_collection.filter.finish.regular")
        )
        XCTAssertEqual(
            CardPrintingPresentation.railSubtitle(for: reverse, among: choices),
            String(localized: "my_collection.filter.finish.reverse")
        )
        XCTAssertEqual(CardPrintingPresentation.identifier(for: regular), CardPrintingPresentation.identifier(for: reverse))
    }

    func testUnknownRawFinishStaysOutOfLabelsAndAmbiguousAliasesStayDistinct() {
        let standard = printing(number: "008", rarity: "Unknown", foil: "supplier-legacy-unknown")
        let first = printing(number: "008", rarity: "Unknown", foil: "normal+stamp-private-sample", suffix: "__a")
        let second = printing(number: "008", rarity: "Unknown", foil: "normal+stamp-other-sample", suffix: "__b")
        XCTAssertNil(CardPrintingPresentation.rarityLabel(for: standard))
        XCTAssertNil(CardPrintingPresentation.finishLabel(for: standard))
        let choices = [standard, first, second]
        let one = CardPrintingPresentation.railTitle(for: first, among: choices)
        let two = CardPrintingPresentation.railTitle(for: second, among: choices)
        XCTAssertNotEqual(one, two)
        XCTAssertFalse(one.contains("private-sample"))
        XCTAssertFalse(two.contains("other-sample"))
    }

    func testAnniversaryStampDoesNotPromoteUnknownSetOrNonPrimaryVariant() {
        let notMainSet = printing(number: "001", set: "30th-c", rarity: "Common", foil: "normal+stamp-30th-anniversary")
        let otherPrinting = printing(
            number: "001", set: "30th", rarity: "Common", foil: "normal+stamp-30th-anniversary", suffix: "__alternate"
        )
        for card in [notMainSet, otherPrinting] {
            let finish = CardPrintingPresentation.finishLabel(for: card)
            XCTAssertTrue(finish?.contains(String(localized: "my_collection.filter.finish.regular")) == true)
            XCTAssertFalse(finish?.contains(String(localized: "printing.presentation.finish.holographic")) == true)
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
