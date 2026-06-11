import Foundation

struct ResolveDeckImportLinesUseCase {
    func execute(
        lines: [DeckImportLine],
        catalog: [PokemonCard]
    ) -> DeckImportResolutionResult {
        var resolvedLines: [DeckResolvedImportLine] = []
        var issues: [DeckImportResolutionIssue] = []

        for line in lines {
            guard let card = resolve(
                line: line,
                catalog: catalog
            ) else {
                issues.append(.cardNotFound(line: line))
                continue
            }

            resolvedLines.append(
                DeckResolvedImportLine(
                    importLine: line,
                    card: card
                )
            )

            if !namesMatch(
                importedName: line.name,
                resolvedName: card.name
            ) {
                issues.append(
                    .nameMismatch(
                        line: line,
                        resolvedCardName: card.name
                    )
                )
            }
        }

        return DeckImportResolutionResult(
            resolvedLines: resolvedLines,
            issues: issues
        )
    }

    private func resolve(
        line: DeckImportLine,
        catalog: [PokemonCard]
    ) -> PokemonCard? {
        catalog.first { card in
            card.setCode.normalizedForSearch == line.setCode.normalizedForSearch &&
                card.collectorNumber.numericText == line.collectorNumber.normalizedCollectorNumber
        }
    }

    private func namesMatch(
        importedName: String,
        resolvedName: String
    ) -> Bool {
        importedName.normalizedForSearch == resolvedName.normalizedForSearch
    }
}

private extension CollectorNumber {
    var numericText: String {
        if let numeric {
            return String(numeric)
        }

        return full.normalizedCollectorNumber
    }
}

private extension String {
    var normalizedCollectorNumber: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "/")
            .first
            .map(String.init) ?? self
    }
}
