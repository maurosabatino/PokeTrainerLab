import XCTest
@testable import PokeTrainerLabDomain

final class CardLanguageTests: XCTestCase {
    func testNamedLanguagesPreserveExistingIdentifiersAndOrder() {
        let languages: [CardLanguage] = [
            .italian, .english, .japanese, .french, .german,
            .spanish, .portuguese, .korean, .chinese
        ]
        XCTAssertEqual(languages.map(\.identifier), [
            "it-IT", "en-US", "ja-JP", "fr-FR", "de-DE",
            "es-ES", "pt-BR", "ko-KR", "zh-TW"
        ])
        XCTAssertEqual(CardLanguage.ownedCopyLanguages, languages)
        XCTAssertEqual(CardLanguage.appDefault, .italian)
    }

    func testOtherLanguageTagsRemainRepresentable() {
        let language = CardLanguage(identifier: "pt-PT")
        XCTAssertEqual(language.identifier, "pt-PT")
        XCTAssertNotEqual(language, .portuguese)
    }
}
