import Foundation
import GRDB
import PokeTrainerLabData
import PokeTrainerLabDomain

struct ReportResolvedCommand {
    func run(
        databasePath: String,
        language: CardLanguage,
        fallback: CardLanguage,
        outputPath: String
    ) async throws -> CLIExitCode {
        let database = try CommandSupport.database(path: databasePath)
        let rawCards = try await loadRawCards(
            from: database,
            primaryLanguage: language.identifier,
            fallbackLanguage: fallback.identifier
        )
        let resolvedCards = try await database.cardRepository.cards()
        let report = ResolvedDataQualityAnalyzer().analyze(ResolvedDataQualityAnalyzer.Input(
            databasePath: databasePath,
            primaryLanguage: language.identifier,
            fallbackLanguage: fallback.identifier,
            rawCards: rawCards,
            resolvedCards: resolvedCards
        ))
        let markdown = MarkdownResolvedReportRenderer().render(report)
        let outputURL = URL(fileURLWithPath: outputPath)
        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try markdown.write(to: outputURL, atomically: true, encoding: .utf8)
        print("Resolved report generated: \(outputPath)")
        return .success
    }

    private func loadRawCards(
        from database: AppDatabase,
        primaryLanguage: String,
        fallbackLanguage: String
    ) async throws -> [ResolvedRawCardRow] {
        try await database.dbWriter.read { db in
            try Row.fetchAll(
                db,
                sql: """
                SELECT id, language, set_code, collector_number_full, rules_json
                FROM pokemon_card
                WHERE language IN (?, ?)
                ORDER BY language, set_code, collector_number_numeric, collector_number_full
                """,
                arguments: [primaryLanguage, fallbackLanguage]
            ).map { row in
                ResolvedRawCardRow(
                    id: row["id"],
                    language: row["language"],
                    setCode: row["set_code"],
                    collectorNumber: row["collector_number_full"],
                    rulesJSON: row["rules_json"]
                )
            }
        }
    }
}

struct ResolvedDataQualityAnalyzer {
    struct Input {
        let databasePath: String
        let primaryLanguage: String
        let fallbackLanguage: String
        let rawCards: [ResolvedRawCardRow]
        let resolvedCards: [PokemonCard]
        var generatedAt: Date = Date()
    }

    func analyze(_ input: Input) -> ResolvedDataQualityReport {
        let databasePath = input.databasePath
        let primaryLanguage = input.primaryLanguage
        let fallbackLanguage = input.fallbackLanguage
        let rawCards = input.rawCards
        let resolvedCards = input.resolvedCards
        let generatedAt = input.generatedAt
        let rawPrimaryCards = rawCards.filter { $0.language == primaryLanguage }
        let fallbackCards = rawCards.filter { $0.language == fallbackLanguage }
        let rawMissingCards = rawPrimaryCards.filter(\.hasEmptyRules)
        let resolvedPrimaryCards = resolvedCards.filter { $0.language.identifier == primaryLanguage }
        let resolvedByID = Dictionary(grouping: resolvedPrimaryCards, by: \.id).mapValues { $0[0] }
        let resolvedMissingRules = resolvedPrimaryCards.filter(\.rules.isEmpty).count
        var setBuckets: [String: ResolvedSetAccumulator] = [:]
        var recoveredByFallback = 0
        var unresolvedMissingRules = 0

        for card in rawMissingCards {
            var bucket = setBuckets[card.setCode] ?? ResolvedSetAccumulator(setCode: card.setCode)
            bucket.rawMissingRules += 1
            if let resolved = resolvedByID[card.id], !resolved.rules.isEmpty {
                recoveredByFallback += 1
                bucket.recoveredByFallback += 1
            } else {
                unresolvedMissingRules += 1
                bucket.stillMissingAfterResolve += 1
            }
            setBuckets[card.setCode] = bucket
        }

        return ResolvedDataQualityReport(
            databasePath: databasePath,
            generatedAt: generatedAt,
            primaryLanguage: primaryLanguage,
            fallbackLanguage: fallbackLanguage,
            rawPrimaryCardsCount: rawPrimaryCards.count,
            fallbackCardsCount: fallbackCards.count,
            rawMissingRules: rawMissingCards.count,
            resolvedMissingRules: resolvedMissingRules,
            rulesRecoveredByFallback: recoveredByFallback,
            unresolvedMissingRules: unresolvedMissingRules,
            sets: setBuckets.values
                .map(\.row)
                .sorted {
                    if $0.rawMissingRules != $1.rawMissingRules {
                        return $0.rawMissingRules > $1.rawMissingRules
                    }
                    return $0.setCode < $1.setCode
                }
        )
    }
}

private struct ResolvedSetAccumulator {
    let setCode: String
    var rawMissingRules = 0
    var recoveredByFallback = 0
    var stillMissingAfterResolve = 0

    var row: ResolvedSetQualityRow {
        ResolvedSetQualityRow(
            setCode: setCode,
            rawMissingRules: rawMissingRules,
            recoveredByFallback: recoveredByFallback,
            stillMissingAfterResolve: stillMissingAfterResolve
        )
    }
}
