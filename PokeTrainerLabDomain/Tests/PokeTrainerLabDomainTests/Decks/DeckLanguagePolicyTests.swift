import Testing
@testable import PokeTrainerLabDomain

struct DeckLanguagePolicyTests {
    
    @Test(arguments: [
        CardLanguage.italian, .english, .french,
        .german, .spanish, .portuguese
    ])
    func europeanPolicyAcceptsInternationalLanguages(
        language: CardLanguage
    ) {
        #expect(DeckLanguagePolicy.europe.allows(language))
    }
    
    @Test
    func testCustomPolicyAcceptsOnlyConfiguredLanguages() {
        let customDeckPolicy = DeckLanguagePolicy(
            allowedLanguageCodes: ["ja"]
        )

        #expect(customDeckPolicy.allows(.japanese))
        #expect(!customDeckPolicy.allows(.italian))
    }
}
