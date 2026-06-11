import Foundation

enum DeckImportResolutionIssue: Hashable {
    case cardNotFound(line: DeckImportLine)
    case nameMismatch(line: DeckImportLine, resolvedCardName: String)
}
