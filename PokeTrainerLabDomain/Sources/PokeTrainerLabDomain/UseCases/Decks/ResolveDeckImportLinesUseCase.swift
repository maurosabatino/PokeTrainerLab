import Foundation

/// Resolves parsed import lines against the local catalog. Per-line failures
/// become `DeckImportResolutionIssue`s rather than thrown errors so the user
/// can review and correct them.
public struct ResolveDeckImportLinesUseCase: Sendable {
    public init() {}

    public func execute(
        lines: [DeckImportLine],
        repository: CardRepository,
        language: CardLanguage
    ) async throws -> DeckImportResolutionResult {
        var resolvedLines: [DeckResolvedImportLine] = []
        var issues: [DeckImportResolutionIssue] = []

        for line in lines {
            do {
                let candidates = try await repository.cards(
                    setAbbreviation: line.setCode,
                    collectorNumber: line.collectorNumber,
                    language: language
                )
                guard !candidates.isEmpty else {
                    issues.append(.cardNotFound(line: line))
                    continue
                }
                // Prefer the non-foil printing; fall back to the first result if
                // every candidate is foil-only.
                let card = candidates.first(where: { $0.foil == nil }) ?? candidates[0]
                resolvedLines.append(DeckResolvedImportLine(importLine: line, card: card))
                if !namesMatch(importedName: line.name, resolvedName: card.name) {
                    issues.append(.nameMismatch(line: line, resolvedCardName: card.name))
                }
            } catch CardRepositoryError.setNotInCatalog {
                issues.append(.setNotInCatalog(line: line))
            }
        }

        return DeckImportResolutionResult(resolvedLines: resolvedLines, issues: issues)
    }

    private func namesMatch(importedName: String, resolvedName: String) -> Bool {
        importedName.normalizedForSearch == resolvedName.normalizedForSearch
    }
}
