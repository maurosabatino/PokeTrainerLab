import PokeTrainerLabDomain
import XCTest

final class CardRuleDisplayTextTests: XCTestCase {
    func testLocalizedEnergyAndLineBreaksPreserveRuleContent() {
        let source = #"Fai 50&times; per ogni Energia <span class="energy-symbol Fire" title="Fuoco">Fire</span>"#
            + "<br>Un’altra frase &amp; simbolo."
        XCTAssertEqual(
            CardRuleDisplayText.plainText(source),
            "Fai 50× per ogni Energia Fuoco\nUn’altra frase & simbolo."
        )
    }

    func testOrdinarySymbolsAndUnrecognizedEntitiesAreNotRemoved() {
        let comparison = "Se 1 < 2 e 3 > 2"
        let encoded = "&#215; · &#x00D7; · &unknown;"
        XCTAssertEqual(CardRuleDisplayText.plainText(comparison), comparison)
        XCTAssertEqual(CardRuleDisplayText.plainText(encoded), "× · × · &unknown;")
    }
}
