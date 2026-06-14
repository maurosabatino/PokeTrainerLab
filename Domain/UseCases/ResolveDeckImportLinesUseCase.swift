import Foundation

struct ResolveDeckImportLinesUseCase {
    func execute(
        lines: [DeckImportLine],
        repository: CardRepository,
        language: CardLanguage
    ) async throws -> DeckImportResolutionResult {
        var resolvedLines: [DeckResolvedImportLine] = []
        var issues: [DeckImportResolutionIssue] = []

        for line in lines {
            guard let card = try await resolve(line: line, repository: repository, language: language) else {
                issues.append(.cardNotFound(line: line))
                continue
            }

            resolvedLines.append(DeckResolvedImportLine(importLine: line, card: card))

            if !namesMatch(importedName: line.name, resolvedName: card.name) {
                issues.append(.nameMismatch(line: line, resolvedCardName: card.name))
            }
        }

        return DeckImportResolutionResult(resolvedLines: resolvedLines, issues: issues)
    }

    private func resolve(
        line: DeckImportLine,
        repository: CardRepository,
        language: CardLanguage
    ) async throws -> PokemonCard? {
        let normalizedSetCode = line.setCode.normalizedForSearch

        if let card = try await repository
            .cards(matchingName: line.name, language: language)
            .first(where: { $0.setCode.normalizedForSearch == normalizedSetCode })
        {
            return card
        }

        return try await repository
            .cards(matchingDeckLimitID: line.name, language: language)
            .first(where: { $0.setCode.normalizedForSearch == normalizedSetCode })
    }

    private func namesMatch(importedName: String, resolvedName: String) -> Bool {
        importedName.normalizedForSearch == resolvedName.normalizedForSearch
    }
}
