import Foundation

struct DeckImportResult: Hashable {
    let lines: [DeckImportLine]
    let ignoredLines: [String]
}
