import Foundation
import GRDB
import PokeTrainerLabData
import PokeTrainerLabDomain

enum CommandSupport {
    static func database(path: String) throws -> AppDatabase {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        return try AppDatabase.onDisk(at: url)
    }

    static func printSyncResult(_ result: SyncResult) {
        print("provider: \(result.provider.rawValue)")
        print("languages: \(result.languages.map(\.identifier).joined(separator: ", "))")
        print("series upserted: \(result.seriesUpserted)")
        print("series skipped: \(result.seriesSkipped)")
        print("sets upserted: \(result.setsUpserted)")
        print("sets skipped: \(result.setsSkipped)")
        print("cards upserted: \(result.cardsUpserted)")
        print("cards skipped: \(result.cardsSkipped)")
        print("partial: \(result.isPartial) complete: \(result.isComplete)")
        for entry in result.coverage {
            let set = entry.setCode.map { " set=\($0)" } ?? ""
            print(
                "coverage scope=\(entry.scope.rawValue) language=\(entry.language.identifier)\(set) "
                    + "obtained=\(entry.obtainedCount)/\(entry.expectedCount) "
                    + "requirement=\(entry.requirement.rawValue) detailFailures=\(entry.failures.count)"
            )
        }
        print("failures: \(result.failures.count)")
        for failure in result.failures {
            let set = failure.setCode.map { " set=\($0)" } ?? ""
            print("failure stage=\(failure.stage.rawValue) language=\(failure.language.identifier)\(set): \(failure.message)")
        }
    }
}

extension DataQualitySnapshot {
    static func load(
        from database: AppDatabase,
        scope: DataQualityScope
    ) async throws -> DataQualitySnapshot {
        try await database.dbWriter.read { db in
            let scopeFilter = ScopeSQLFilter(scope: scope)
            return DataQualitySnapshot(
                series: try loadSeries(db),
                sets: try loadSets(db, scopeFilter: scopeFilter),
                cards: try loadCards(db, scopeFilter: scopeFilter),
                ownerships: try loadOwnerships(db)
            )
        }
    }

    static func loadLanguageComparison(
        from database: AppDatabase,
        setCode: String,
        primaryLanguage: String,
        fallbackLanguage: String
    ) async throws -> DataQualitySnapshot {
        try await database.dbWriter.read { db in
            let scopeFilter = ScopeSQLFilter(
                setCode: setCode,
                primaryLanguage: primaryLanguage,
                fallbackLanguage: fallbackLanguage
            )
            return DataQualitySnapshot(
                series: try loadSeries(db),
                sets: try loadSets(db, scopeFilter: scopeFilter),
                cards: try loadCards(db, scopeFilter: scopeFilter),
                ownerships: try loadOwnerships(db)
            )
        }
    }

    private static func loadSeries(_ db: Database) throws -> [SeriesDiagnosticRow] {
        try Row.fetchAll(db, sql: "SELECT id, name, number_of_set FROM series").map { row in
            SeriesDiagnosticRow(id: row["id"], name: row["name"], numberOfSet: row["number_of_set"])
        }
    }

    private static func loadSets(_ db: Database, scopeFilter: ScopeSQLFilter) throws -> [SetDiagnosticRow] {
        try Row.fetchAll(
            db,
            sql: """
            SELECT code, language, name, records_count
            FROM card_set
            \(scopeFilter.setWhere)
            ORDER BY language, code
            """,
            arguments: scopeFilter.arguments
        ).map { row in
            SetDiagnosticRow(
                code: row["code"],
                language: row["language"],
                name: row["name"],
                recordsCount: row["records_count"]
            )
        }
    }

    private static func loadCards(_ db: Database, scopeFilter: ScopeSQLFilter) throws -> [CardDiagnosticRow] {
        try Row.fetchAll(
            db,
            sql: """
            SELECT id, language, set_code, name, card_type, collector_number_full,
                   rarity_designation, variant_id, functional_card_id, deck_limit_id,
                   image_front, pokemon_details_json, trainer_details_json,
                   energy_details_json, rules_json, source_provider
            FROM pokemon_card
            \(scopeFilter.cardWhere)
            ORDER BY language, set_code, collector_number_numeric, collector_number_full
            """,
            arguments: scopeFilter.arguments
        ).map { row in
            CardDiagnosticRow(
                id: row["id"],
                language: row["language"],
                setCode: row["set_code"],
                name: row["name"],
                cardType: row["card_type"],
                collectorNumber: row["collector_number_full"],
                rarity: row["rarity_designation"],
                variantID: row["variant_id"],
                functionalCardID: row["functional_card_id"],
                deckLimitID: row["deck_limit_id"],
                imageFront: row["image_front"],
                pokemonDetailsJSON: row["pokemon_details_json"],
                trainerDetailsJSON: row["trainer_details_json"],
                energyDetailsJSON: row["energy_details_json"],
                rulesJSON: row["rules_json"],
                sourceProvider: row["source_provider"]
            )
        }
    }

    private static func loadOwnerships(_ db: Database) throws -> [OwnershipDiagnosticRow] {
        try Row.fetchAll(db, sql: "SELECT variant_id, copies_count FROM card_ownership").map { row in
            OwnershipDiagnosticRow(variantID: row["variant_id"], copiesCount: row["copies_count"])
        }
    }
}

private struct ScopeSQLFilter {
    let setWhere: String
    let cardWhere: String
    let arguments: StatementArguments

    init(scope: DataQualityScope) {
        switch scope {
        case .database:
            self.init(setWhere: "", cardWhere: "", arguments: [])
        case let .set(code, language):
            self.init(setCode: code, primaryLanguage: language, fallbackLanguage: "en-US")
        }
    }

    init(setCode: String, primaryLanguage: String, fallbackLanguage: String) {
        self.setWhere = "WHERE code = ? AND language IN (?, ?)"
        self.cardWhere = "WHERE set_code = ? AND language IN (?, ?)"
        self.arguments = [setCode, primaryLanguage, fallbackLanguage]
    }

    private init(setWhere: String, cardWhere: String, arguments: StatementArguments) {
        self.setWhere = setWhere
        self.cardWhere = cardWhere
        self.arguments = arguments
    }
}
