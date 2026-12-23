import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class CardLanguageTests {
    @Test
    func testNamedLanguagesPreserveExistingIdentifiersAndOrder() {
        let languages: [CardLanguage] = [
            .italian, .english, .japanese, .french, .german,
            .spanish, .portuguese, .korean, .chinese
        ]
        #expect((languages.map(\.identifier)) == [
            "it-IT", "en-US", "ja-JP", "fr-FR", "de-DE",
            "es-ES", "pt-BR", "ko-KR", "zh-TW"
        ])
        #expect((CardLanguage.ownedCopyLanguages) == languages)
        #expect((CardLanguage.appDefault) == .italian)
    }

    @Test
    func testOtherLanguageTagsRemainRepresentable() {
        let language = CardLanguage(identifier: "pt-PT")
        #expect((language.identifier) == "pt-PT")
        #expect(language != .portuguese)
    }
}
