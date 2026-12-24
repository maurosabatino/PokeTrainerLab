import Foundation
import PokeTrainerLabDomain

enum CLICommand: Equatable {
    case auditReprints(input: String, output: String)
    case auditArtworkInventory(database: String, output: String)
    case validateCatalogResources
    case validateCatalogSnapshot(directory: String?)
    case reset(database: String)
    case syncMetadata(database: String, language: CardLanguage)
    case syncCards(database: String, set: String, language: CardLanguage)
    case syncCatalog(database: String, language: CardLanguage)
    case compareLanguage(database: String, set: String, primary: CardLanguage, fallback: CardLanguage)
    case inspectSet(database: String, set: String, language: CardLanguage)
    case validate(database: String)
    case validateSet(database: String, set: String, language: CardLanguage)
    case report(database: String, output: String)
    case reportResolved(database: String, language: CardLanguage, fallback: CardLanguage, output: String)
    case reportSet(database: String, set: String, language: CardLanguage, output: String)
}

struct CLIArguments {
    let command: CLICommand

    static func parse(_ rawArguments: [String]) throws -> CLIArguments {
        var arguments = rawArguments
        if arguments.first?.hasSuffix("PokeTrainerDataCLI") == true {
            arguments.removeFirst()
        }
        guard let commandName = arguments.first else {
            throw CLIUsageError("Missing command.")
        }
        let options = try parseOptions(Array(arguments.dropFirst()))
        switch commandName {
        case "audit-artwork-inventory":
            guard Set(options.keys) == ["database", "output"] else { throw CLIUsageError("Expected --database and --output.") }
            return CLIArguments(command: .auditArtworkInventory(database: try required("database", in: options), output: try required("output", in: options)))
        case "audit-reprints":
            guard Set(options.keys) == ["input", "output"] else { throw CLIUsageError("Expected --input and --output.") }
            return CLIArguments(command: .auditReprints(input: try required("input", in: options), output: try required("output", in: options)))
        case "validate-catalog-snapshot":
            guard options.keys.allSatisfy({ $0 == "directory" }) else { throw CLIUsageError("Unexpected options for validate-catalog-snapshot.") }
            return CLIArguments(command: .validateCatalogSnapshot(directory: options["directory"]))
        case "validate-catalog-resources":
            guard options.isEmpty else { throw CLIUsageError("Unexpected options for validate-catalog-resources.") }
            return CLIArguments(command: .validateCatalogResources)
        case "reset":
            return CLIArguments(command: .reset(database: try required("database", in: options)))
        case "sync-metadata", "sync-cards", "sync-catalog":
            return try CLIArguments(command: parseSyncCommand(commandName, options: options))
        case "compare-language", "inspect-set":
            return try CLIArguments(command: parseInspectionCommand(commandName, options: options))
        case "validate", "validate-set":
            return try CLIArguments(command: parseValidationCommand(commandName, options: options))
        case "report", "report-resolved", "report-set":
            return try CLIArguments(command: parseReportCommand(commandName, options: options))
        default:
            throw CLIUsageError("Unknown command: \(commandName)")
        }
    }

    static func usage() -> String {
        """
        Usage:
          PokeTrainerDataCLI audit-reprints --input <audit.json> --output <report.json>
          PokeTrainerDataCLI audit-artwork-inventory --database <path> --output <path>
          PokeTrainerDataCLI validate-catalog-resources
          PokeTrainerDataCLI validate-catalog-snapshot [--directory <path>]
          PokeTrainerDataCLI reset --database <path>
          PokeTrainerDataCLI sync-metadata --database <path> --language <id>
          PokeTrainerDataCLI sync-cards --database <path> --set <code> --language <id>
          PokeTrainerDataCLI sync-catalog --database <path> --language <id>
          PokeTrainerDataCLI compare-language --database <path> --set <code> --primary <id> --fallback <id>
          PokeTrainerDataCLI inspect-set --database <path> --set <code> --language <id>
          PokeTrainerDataCLI validate --database <path>
          PokeTrainerDataCLI validate-set --database <path> --set <code> --language <id>
          PokeTrainerDataCLI report --database <path> --output <path>
          PokeTrainerDataCLI report-resolved --database <path> --language <id> --fallback <id> --output <path>
          PokeTrainerDataCLI report-set --database <path> --set <code> --language <id> --output <path>
        """
    }

    private static func parseOptions(_ arguments: [String]) throws -> [String: String] {
        var result: [String: String] = [:]
        var index = 0
        while index < arguments.count {
            let key = normalizedOptionName(arguments[index])
            guard let key else {
                throw CLIUsageError("Expected option, got: \(arguments[index])")
            }
            let valueIndex = index + 1
            guard valueIndex < arguments.count, normalizedOptionName(arguments[valueIndex]) == nil else {
                throw CLIUsageError("Missing value for --\(key).")
            }
            result[key] = arguments[valueIndex]
            index += 2
        }
        return result
    }

    private static func normalizedOptionName(_ value: String) -> String? {
        if value.hasPrefix("--") {
            return String(value.dropFirst(2))
        }
        if value.hasPrefix("–") {
            return String(value.dropFirst())
        }
        return nil
    }

    private static func required(_ name: String, in options: [String: String]) throws -> String {
        guard let value = options[name], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CLIUsageError("Missing required option --\(name).")
        }
        return value
    }

    private static func parseSyncCommand(_ commandName: String, options: [String: String]) throws -> CLICommand {
        let database = try required("database", in: options)
        let language = CardLanguage(identifier: try required("language", in: options))
        switch commandName {
        case "sync-metadata":
            return .syncMetadata(database: database, language: language)
        case "sync-cards":
            return .syncCards(database: database, set: try required("set", in: options), language: language)
        default:
            return .syncCatalog(database: database, language: language)
        }
    }

    private static func parseInspectionCommand(_ commandName: String, options: [String: String]) throws -> CLICommand {
        let database = try required("database", in: options)
        let set = try required("set", in: options)
        if commandName == "compare-language" {
            return .compareLanguage(
                database: database,
                set: set,
                primary: CardLanguage(identifier: try required("primary", in: options)),
                fallback: CardLanguage(identifier: try required("fallback", in: options))
            )
        }
        return .inspectSet(
            database: database,
            set: set,
            language: CardLanguage(identifier: try required("language", in: options))
        )
    }

    private static func parseValidationCommand(_ commandName: String, options: [String: String]) throws -> CLICommand {
        let database = try required("database", in: options)
        if commandName == "validate" {
            return .validate(database: database)
        }
        return .validateSet(
            database: database,
            set: try required("set", in: options),
            language: CardLanguage(identifier: try required("language", in: options))
        )
    }

    private static func parseReportCommand(_ commandName: String, options: [String: String]) throws -> CLICommand {
        let database = try required("database", in: options)
        let output = try required("output", in: options)
        if commandName == "report" {
            return .report(database: database, output: output)
        }
        if commandName == "report-resolved" {
            return .reportResolved(
                database: database,
                language: CardLanguage(identifier: try required("language", in: options)),
                fallback: CardLanguage(identifier: try required("fallback", in: options)),
                output: output
            )
        }
        return .reportSet(
            database: database,
            set: try required("set", in: options),
            language: CardLanguage(identifier: try required("language", in: options)),
            output: output
        )
    }
}

struct CLIUsageError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
