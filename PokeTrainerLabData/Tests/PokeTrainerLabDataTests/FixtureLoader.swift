import Foundation
import XCTest
@testable import PokeTrainerLabData

enum FixtureLoader {
    /// Loads a JSON fixture from `Tests/Fixtures/` as Data.
    static func data(_ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
            ?? Bundle.module.url(forResource: name, withExtension: "json")
        else {
            XCTFail("Fixture not found: \(name).json", file: file, line: line)
            throw NSError(domain: "FixtureLoader", code: -1)
        }
        return try Data(contentsOf: url)
    }
}
