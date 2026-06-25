import Foundation

enum ASEFError: Error, CustomStringConvertible {
    case unsupportedCommand(String)
    case unsupportedFormat(String)

    var description: String {
        switch self {
        case .unsupportedCommand(let command):
            "Unsupported command: \(command)"
        case .unsupportedFormat(let format):
            "Unsupported format: \(format)"
        }
    }
}

struct CLIOptions {
    let path: String
    let format: String
}

func parseArguments(_ arguments: [String]) throws -> CLIOptions {
    guard arguments.first == "analyze" else {
        throw ASEFError.unsupportedCommand(arguments.first ?? "")
    }

    var path = FileManager.default.currentDirectoryPath
    var format = "markdown"
    var index = 1

    while index < arguments.count {
        let argument = arguments[index]
        switch argument {
        case "--path":
            if index + 1 < arguments.count {
                path = arguments[index + 1]
                index += 2
            } else {
                index += 1
            }
        case "--format":
            if index + 1 < arguments.count {
                format = arguments[index + 1]
                index += 2
            } else {
                index += 1
            }
        default:
            index += 1
        }
    }

    return CLIOptions(path: path, format: format)
}

func run() throws {
    let options = try parseArguments(Array(CommandLine.arguments.dropFirst()))
    let report = try RepositoryAnalyzer().analyze(path: options.path)

    switch options.format {
    case "markdown":
        print(MarkdownRenderer().render(report))
    case "json":
        print(try JSONRenderer().render(report))
    default:
        throw ASEFError.unsupportedFormat(options.format)
    }
}

do {
    try run()
} catch {
    FileHandle.standardError.write(Data("asef: \(error)\n".utf8))
    exit(1)
}
