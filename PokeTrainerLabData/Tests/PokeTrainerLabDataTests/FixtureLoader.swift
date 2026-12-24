import Foundation
import Testing
@testable import PokeTrainerLabData

enum FixtureLoader {
    /// Loads a JSON fixture from `Tests/Fixtures/` as Data.
    static func data(_ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
            ?? Bundle.module.url(forResource: name, withExtension: "json")
        else {
            Issue.record(Comment(rawValue: "Fixture not found: \(name).json"), sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
            throw NSError(domain: "FixtureLoader", code: -1)
        }
        return try Data(contentsOf: url)
    }
}
