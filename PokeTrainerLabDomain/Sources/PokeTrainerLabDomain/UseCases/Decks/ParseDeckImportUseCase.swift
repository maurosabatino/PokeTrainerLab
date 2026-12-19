import Foundation

/// Parses PTCGL / Limitless / Italian TCGLive deck list text into structured
/// `DeckImportLine`s. Pure synchronous logic — IO-free.
public struct ParseDeckImportUseCase: Sendable {
    /// Hard input bounds: a pasted/fetched decklist is untrusted input.
    /// A real 60-card list is a few KB and well under 100 lines; these
    /// caps are generous headroom, not a format restriction. Anything
    /// past them is dropped (never allocated or rendered without limit).
    public static let maxTextCharacters = 100_000
    public static let maxLines = 500
    public static let maxLineCharacters = 500
    public static let maxNameCharacters = 120
    public static let maxSetCodeCharacters = 12
    public static let maxCollectorNumberCharacters = 12
    public static let quantityRange = 1...60

    public init() {}

    public func execute(text: String) -> DeckImportResult {
        var currentSection = DeckSection.unknown
        var parsedLines: [DeckImportLine] = []
        var ignoredLines: [String] = []

        // Cap before splitting so a multi-MB paste is never fully
        // materialised as an array of lines.
        let cappedText = text.prefix(Self.maxTextCharacters)
        var processedLines = 0
        for rawSubstring in cappedText.split(whereSeparator: \.isNewline) {
            let rawLine = rawSubstring.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawLine.isEmpty else { continue }
            guard processedLines < Self.maxLines else { break }
            processedLines += 1
            // An over-long line cannot be a card line (field caps below);
            // keep a bounded copy in the ignored list for the preview.
            guard rawLine.count <= Self.maxLineCharacters else {
                ignoredLines.append(String(rawLine.prefix(Self.maxLineCharacters)))
                continue
            }
            let normalizedLine = rawLine.normalizedForSearch
            if isFooterLine(normalizedLine) { continue }
            if let section = parseSection(rawLine) {
                currentSection = section
                continue
            }
            guard let parsedLine = parseCardLine(rawLine, section: currentSection) else {
                ignoredLines.append(rawLine)
                continue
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
              Self.quantityRange.contains(quantity)
        else { return nil }

        let collectorNumber = components[components.count - 1]
        let setCode = components[components.count - 2]
        let name = components[1 ..< (components.count - 2)].joined(separator: " ")
        guard !name.isEmpty,
              name.count <= Self.maxNameCharacters,
              setCode.count <= Self.maxSetCodeCharacters,
              collectorNumber.count <= Self.maxCollectorNumberCharacters
        else { return nil }

        return DeckImportLine(
            quantity: quantity,
            name: name,
            setCode: setCode.uppercased(),
            collectorNumber: collectorNumber,
            section: section
        )
    }
}
