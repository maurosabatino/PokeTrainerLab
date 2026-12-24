import Foundation

/// Versioned, self-contained deck share payload (QR / pasted text).
/// Carries only import lines (quantity, name, set abbreviation, collector
/// number, section) plus the deck name: the receiving app resolves them
/// against its own catalog through the normal import preview, so a share
/// never smuggles card identities the receiver has not verified.
public struct DeckSharePayload: Sendable, Hashable, Codable {
    public static let currentVersion = 1
    /// Conservative QR budget in characters. A version-40 QR at medium
    /// error correction holds ~2,331 bytes; staying under 2,000 keeps the
    /// code scannable on a phone screen instead of merely encodable.
    public static let qrCharacterLimit = 2_000
    /// Hard decode limits: a pasted payload is untrusted input.
    public static let maxEncodedCharacters = 20_000
    public static let maxLines = 200
    public static let maxNameCharacters = 120

    public let version: Int
    public let deckName: String
    public let lines: [DeckImportLine]

    public init(version: Int = DeckSharePayload.currentVersion, deckName: String, lines: [DeckImportLine]) {
        self.version = version
        self.deckName = deckName
        self.lines = lines
    }

    public var totalCards: Int {
        Int.saturatedSum(lines.map(\.quantity))
    }

    /// Plain decklist text for the existing import parser/preview.
    public var decklistText: String {
        let sections: [(DeckSection, String)] = [(.pokemon, "Pokémon:"), (.trainer, "Trainer:"), (.energy, "Energy:")]
        var blocks: [String] = []
        for (section, header) in sections {
            let group = lines.filter { $0.section == section }
            guard !group.isEmpty else { continue }
            let rendered = group.map { "\($0.quantity) \($0.name) \($0.setCode) \($0.collectorNumber)" }
            blocks.append(([header] + rendered).joined(separator: "\n"))
        }
        let unknown = lines.filter { $0.section == .unknown }
        if !unknown.isEmpty {
            blocks.append(unknown.map { "\($0.quantity) \($0.name) \($0.setCode) \($0.collectorNumber)" }
                .joined(separator: "\n"))
        }
        return blocks.joined(separator: "\n\n")
    }
}

public enum DeckShareCodecError: Error, Equatable, Sendable {
    case emptyDeck
    case tooManyLines(count: Int, limit: Int)
    case nameTooLong(limit: Int)
    case invalidQuantity(lineIndex: Int)
    case malformedPayload
    case unsupportedVersion(Int)
    case checksumMismatch
    case payloadTooLarge(limit: Int)
    case compressionFailed
}

/// Result of encoding: the share string plus whether it honestly fits a
/// scannable QR code. Oversized decks still produce a copyable payload;
/// the UI must say so instead of rendering an unscannable QR.
public struct DeckShareEncoded: Sendable, Hashable {
    public let text: String
    public let characterCount: Int
    public let fitsQRCode: Bool

    public init(text: String, characterCount: Int, fitsQRCode: Bool) {
        self.text = text
        self.characterCount = characterCount
        self.fitsQRCode = fitsQRCode
    }
}
