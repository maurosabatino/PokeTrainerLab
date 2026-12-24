import Foundation
import PokeTrainerLabData

let exitCode = await PokeTrainerDataCLI.run(rawArguments: CommandLine.arguments)
Foundation.exit(exitCode.rawValue)

enum PokeTrainerDataCLI {
    static func run(rawArguments: [String]) async -> CLIExitCode {
        do {
            let arguments = try CLIArguments.parse(rawArguments)
            return try await run(arguments.command)
        } catch let error as CLIUsageError {
            print("Usage error: \(error.description)")
            print(CLIArguments.usage())
            return .usageError
        } catch {
            print("Error: \(error)")
            return .runtimeError
        }
    }

    static func run(_ command: CLICommand) async throws -> CLIExitCode {
        switch command {
        case let .auditArtworkInventory(database, output):
            return try await AuditArtworkInventoryCommand().run(databasePath: database, outputPath: output)
        case let .auditReprints(input, output):
            return try await AuditReprintsCommand().run(inputPath: input, outputPath: output)
        case let .validateCatalogSnapshot(directory):
            let reader = try directory.map { try CatalogSnapshotReader(root: URL(fileURLWithPath: $0)) } ?? CatalogSnapshotReader.bundled()
            let report = try reader.validate()
            print("Snapshot verified: \(reader.manifest.setCount) sets, \(reader.manifest.cardCount) public cards; completeGlobalCatalog=false")
            print("Coverage: \(reader.manifest.coverage.sorted { $0.key < $1.key })")
            print("Runtime incompatible cards: \(report.incompatibleCardCount)")
            for (issue, count) in report.compatibilityIssues.sorted(by: { $0.key < $1.key }) { print("\(count) \(issue)") }
            return report.incompatibleCardCount == 0 ? .success : .validationFailed
        case .validateCatalogResources:
            for manifest in try CatalogResourceValidation.validateBundledCatalog() {
                print("\(manifest.bundle): \(manifest.resources.count) resources verified; completeGlobalCatalog=false")
            }
            return .success
        case let .reset(database):
            return try await ResetCommand().run(databasePath: database)
        case let .syncMetadata(database, language):
            return try await SyncMetadataCommand().run(databasePath: database, language: language)
        case let .syncCards(database, set, language):
            return try await SyncCardsCommand().run(databasePath: database, setCode: set, language: language)
        case let .syncCatalog(database, language):
            return try await SyncCatalogCommand().run(databasePath: database, language: language)
        case let .compareLanguage(database, set, primary, fallback):
            return try await CompareLanguageCommand().run(
                databasePath: database,
                setCode: set,
                primary: primary,
                fallback: fallback
            )
        case let .inspectSet(database, set, language):
            return try await InspectSetCommand().run(databasePath: database, setCode: set, language: language)
        case let .validate(database):
            return try await ValidateCommand().run(databasePath: database, scope: .database)
        case let .validateSet(database, set, language):
            return try await ValidateCommand().run(
                databasePath: database,
                scope: .set(code: set, language: language.identifier)
            )
        case let .report(database, output):
            return try await ReportCommand().run(databasePath: database, scope: .database, outputPath: output)
        case let .reportResolved(database, language, fallback, output):
            return try await ReportResolvedCommand().run(
                databasePath: database,
                language: language,
                fallback: fallback,
                outputPath: output
            )
        case let .reportSet(database, set, language, output):
            return try await ReportCommand().run(
                databasePath: database,
                scope: .set(code: set, language: language.identifier),
                outputPath: output
            )
        }
    }
}
