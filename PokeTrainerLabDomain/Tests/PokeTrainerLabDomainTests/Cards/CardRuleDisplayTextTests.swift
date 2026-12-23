import PokeTrainerLabDomain
import Foundation
import Testing

@Suite(.serialized)
final class CardRuleDisplayTextTests {
    @Test
    func testLocalizedEnergyAndLineBreaksPreserveRuleContent() {
        let source = #"Fai 50&times; per ogni Energia <span class="energy-symbol Fire" title="Fuoco">Fire</span>"#
            + "<br>Un’altra frase &amp; simbolo."
        #expect((CardRuleDisplayText.plainText(source)) == "Fai 50× per ogni Energia Fuoco\nUn’altra frase & simbolo.")
    }

    @Test
    func testOrdinarySymbolsAndUnrecognizedEntitiesAreNotRemoved() {
        let comparison = "Se 1 < 2 e 3 > 2"
        let encoded = "&#215; · &#x00D7; · &unknown;"
        #expect((CardRuleDisplayText.plainText(comparison)) == comparison)
        #expect((CardRuleDisplayText.plainText(encoded)) == "× · × · &unknown;")
    }
}
