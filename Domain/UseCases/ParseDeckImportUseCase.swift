import Foundation

struct ParseDeckImportUseCase {
    func execute(text: String) -> DeckImportResult {
        var currentSection = DeckSection.unknown
        var parsedLines: [DeckImportLine] = []
        var ignoredLines: [String] = []

        text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .forEach { rawLine in
                if let section = parseSection(rawLine) {
                    currentSection = section
                    return
                }

                guard let parsedLine = parseCardLine(
                    rawLine,
                    section: currentSection
                ) else {
                    ignoredLines.append(rawLine)
                    return
                }

                parsedLines.append(parsedLine)
            }

        return DeckImportResult(
            lines: parsedLines,
            ignoredLines: ignoredLines
        )
    }

    private func parseSection(_ line: String) -> DeckSection? {
        let normalizedLine = line.normalizedForSearch

        if normalizedLine.hasPrefix("pokemon:") ||
            normalizedLine.hasPrefix("pokémon:")
        {
            return .pokemon
        }

        if normalizedLine.hasPrefix("trainer:") ||
            normalizedLine.hasPrefix("allenatore:") ||
            normalizedLine.hasPrefix("allenatori:")
        {
            return .trainer
        }

        if normalizedLine.hasPrefix("energy:") ||
            normalizedLine.hasPrefix("energia:") ||
            normalizedLine.hasPrefix("energie:")
        {
            return .energy
        }

        return nil
    }

    private func parseCardLine(
        _ line: String,
        section: DeckSection
    ) -> DeckImportLine? {
        let components = line
            .split(separator: " ")
            .map(String.init)

        guard components.count >= 4,
              let quantity = Int(components[0]),
              quantity > 0
        else {
            return nil
        }

        let collectorNumber = components[components.count - 1]
        let setCode = components[components.count - 2]
        let name = components[1 ..< (components.count - 2)]
            .joined(separator: " ")

        guard !name.isEmpty else {
            return nil
        }

        return DeckImportLine(
            quantity: quantity,
            name: name,
            setCode: setCode.uppercased(),
            collectorNumber: collectorNumber,
            section: section
        )
    }
}
