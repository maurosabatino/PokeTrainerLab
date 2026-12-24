import Foundation
import Testing
@testable import PokeTrainerDataCLI

@Suite(.serialized)
final class CLIArgumentsTests {
    @Test
    func parseReprintAuditRequiresInputAndOutput() throws {
        let arguments = try CLIArguments.parse([
            "PokeTrainerDataCLI", "audit-reprints", "--input", "audit.json", "--output", "result.json"
        ])
        #expect(arguments.command == .auditReprints(input: "audit.json", output: "result.json"))
        #expect(throws: CLIUsageError.self) {
            try CLIArguments.parse(["PokeTrainerDataCLI", "audit-reprints", "--input", "audit.json"])
        }
    }

    @Test
    func test_parseResetWithDatabase() throws {
        let arguments = try CLIArguments.parse([
            "PokeTrainerDataCLI",
            "reset",
            "--database",
            "../Data/poketrainerlab.sqlite"
        ])

        #expect((arguments.command) == .reset(database: "../Data/poketrainerlab.sqlite"))
    }

    @Test
    func test_parseSetLanguageAndOutput() throws {
        let arguments = try CLIArguments.parse([
            "PokeTrainerDataCLI",
            "report-set",
            "--database",
            "../Data/poketrainerlab.sqlite",
            "--set",
            "sv10",
            "--language",
            "it-IT",
            "--output",
            "../DataReports/sv10.md"
        ])

        #expect((arguments.command) == .reportSet(
            database: "../Data/poketrainerlab.sqlite",
            set: "sv10",
            language: .init(identifier: "it-IT"),
            output: "../DataReports/sv10.md"
        ))
    }

    @Test
    func test_parseSyncCatalogWithDatabaseAndLanguage() throws {
        let arguments = try CLIArguments.parse([
            "PokeTrainerDataCLI",
            "sync-catalog",
            "--database",
            "../Data/poketrainerlab.sqlite",
            "--language",
            "it-IT"
        ])

        #expect((arguments.command) == .syncCatalog(database: "../Data/poketrainerlab.sqlite", language: .init(identifier: "it-IT")))
    }

    @Test
    func test_parseCompareLanguage() throws {
        let arguments = try CLIArguments.parse([
            "PokeTrainerDataCLI",
            "compare-language",
            "--database",
            "../Data/poketrainerlab.sqlite",
            "--set",
            "bw7",
            "--primary",
            "it-IT",
            "--fallback",
            "en-US"
        ])

        #expect((arguments.command) == .compareLanguage(
            database: "../Data/poketrainerlab.sqlite",
            set: "bw7",
            primary: .init(identifier: "it-IT"),
            fallback: .init(identifier: "en-US")
        ))
    }

    @Test
    func test_parseReportResolved() throws {
        let arguments = try CLIArguments.parse([
            "PokeTrainerDataCLI",
            "report-resolved",
            "--database",
            "../Data/poketrainerlab.sqlite",
            "--language",
            "it-IT",
            "--fallback",
            "en-US",
            "--output",
            "../DataReports/resolved-data-quality.md"
        ])

        #expect((arguments.command) == .reportResolved(
            database: "../Data/poketrainerlab.sqlite",
            language: .init(identifier: "it-IT"),
            fallback: .init(identifier: "en-US"),
            output: "../DataReports/resolved-data-quality.md"
        ))
    }
}
