import Foundation
import Testing
@testable import PokeTrainerDataCLI

@Suite(.serialized)
final class MarkdownDataQualityReportRendererTests {
    @Test
    func test_render_containsRequiredSections() {
        let report = DataQualityReport(
            databasePath: "test.sqlite",
            generatedAt: Date(timeIntervalSince1970: 0),
            scope: .database,
            summary: DataQualitySummary(
                seriesCount: 1,
                setsCount: 1,
                cardsCount: 1,
                ownershipRowsCount: 0,
                decksCount: nil,
                uniqueVariantIDCount: 1,
                uniqueFunctionalCardIDCount: 1,
                uniqueDeckLimitIDCount: 1,
                duplicateVariantIDCount: 0,
                pokemonCount: 1,
                trainerCount: 0,
                energyCount: 0,
                unknownTypeCount: 0,
                cardsWithImageCount: 1,
                cardsWithoutImageCount: 0,
                totalOwnedCopies: 0,
                negativeOwnershipRowsCount: 0
            ),
            languageFallbackAnalysis: LanguageFallbackAnalysis(
                primaryLanguage: "it-IT",
                fallbackLanguage: "en-US",
                cardsWithMissingLocalizedRules: 1,
                fallbackAvailable: 1,
                fallbackUnavailable: 0,
                providerGapAllLanguages: 0,
                topSetsByFallbackAvailability: [
                    SetFallbackAvailability(
                        setCode: "bw7",
                        missingLocalizedRules: 1,
                        fallbackAvailable: 1,
                        fallbackUnavailable: 0,
                        providerGapAllLanguages: 0
                    )
                ]
            ),
            issues: [
                DataQualityIssue(
                    severity: .error,
                    code: "card_missing_variant_id",
                    message: "Card has empty variantID.",
                    entity: "pokemon_card",
                    entityID: nil
                ),
                DataQualityIssue(
                    severity: .warning,
                    code: "card_missing_image",
                    message: "Card has no front image.",
                    entity: "pokemon_card",
                    entityID: "sv10-001_it-IT"
                )
            ],
            limitations: []
        )

        let markdown = MarkdownDataQualityReportRenderer().render(report)

        #expect(markdown.contains("## Summary"))
        #expect(markdown.contains("## Errors"))
        #expect(markdown.contains("## Warnings"))
        #expect(markdown.contains("## Language Fallback Analysis"))
        #expect(markdown.contains("## SQL Debug Queries"))
    }
}
