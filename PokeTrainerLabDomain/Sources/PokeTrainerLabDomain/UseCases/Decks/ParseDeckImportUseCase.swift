import Foundation

/// Parses PTCGL / Limitless / Italian TCGLive deck list text into structured
/// `DeckImportLine`s. Pure synchronous logic — IO-free.
public struct ParseDeckImportUseCase: Sendable {
    public init() {}

    public func execute(text: String) -> DeckImportResult {
        var currentSection = DeckSection.unknown
        var parsedLines: [DeckImportLine] = []
        var ignoredLines: [String] = []

        text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .forEach { rawLine in
                let normalizedLine = rawLine.normalizedForSearch
                if isFooterLine(normalizedLine) { return }
                if let section = parseSection(rawLine) {
                    currentSection = section
                    return
                }
                guard let parsedLine = parseCardLine(rawLine, section: currentSection) else {
                    ignoredLines.append(rawLine)
                    return
                }
                parsedLines.append(parsedLine)
            }

        return DeckImportResult(lines: parsedLines, ignoredLines: ignoredLines)
    }

    // MARK: - Helpers

    private func isFooterLine(_ normalizedLine: String) -> Bool {
        normalizedLine.hasPrefix("total cards:") || normalizedLine.hasPrefix("totale carte:")
    }

    private func parseSection(_ line: String) -> DeckSection? {
        let normalized = line.normalizedForSearch
        if normalized.hasPrefix("pokemon:") || normalized.hasPrefix("pokémon:") {
            return .pokemon
        }
        // "Carte Allenatore:" is the TCG Live IT label for the Trainer section.
        // Checked before "allenatore:" since the longer prefix wouldn't match otherwise.
        if normalized.hasPrefix("carte allenatore:")
            || normalized.hasPrefix("trainer:")
            || normalized.hasPrefix("allenatore:")
            || normalized.hasPrefix("allenatori:") {
            return .trainer
        }
        if normalized.hasPrefix("energy:")
            || normalized.hasPrefix("energia:")
            || normalized.hasPrefix("energie:") {
            return .energy
        }
        return nil
    }

    private func parseCardLine(_ line: String, section: DeckSection) -> DeckImportLine? {
        let components = line.split(separator: " ").map(String.init)
        guard components.count >= 4,
              let quantity = Int(components[0]),
              quantity > 0
        else { return nil }

        let collectorNumber = components[components.count - 1]
        let setCode = components[components.count - 2]
        let name = components[1 ..< (components.count - 2)].joined(separator: " ")
        guard !name.isEmpty else { return nil }

        return DeckImportLine(
            quantity: quantity,
            name: name,
            setCode: setCode.uppercased(),
            collectorNumber: collectorNumber,
            section: section
        )
    }
}
