import Foundation

struct DeckImportResolutionResult: Hashable {
    let resolvedLines: [DeckResolvedImportLine]
    let issues: [DeckImportResolutionIssue]
}
