import Foundation

/// Encodes/decodes `DeckSharePayload` as
/// `PTLDECK<version>.<base64url(zlib(json))>.<crc32-hex>`.
/// Foundation compression only; no new dependency. The checksum detects
/// truncated/corrupted pastes and scans before any import preview opens.
public struct DeckShareCodecUseCase: Sendable {
    private static let prefix = "PTLDECK"

    public init() {}

    /// Builds a payload from a deck and the catalog cards it references.
    /// Cards missing from the catalog fall back to the deck's unresolved
    /// import lines, so nothing is silently dropped from the share.
    public func payload(deck: Deck, cardsByVariantID: [String: PokemonCard]) -> DeckSharePayload {
        var lines: [DeckImportLine] = []
        for deckCard in deck.cards {
            guard let card = cardsByVariantID[deckCard.variantID] else { continue }
            let abbreviation = card.setAbbreviation.isEmpty
                ? card.setCode.uppercased() : card.setAbbreviation.uppercased()
            lines.append(DeckImportLine(
                quantity: deckCard.quantity,
                name: card.name,
                setCode: abbreviation,
                collectorNumber: card.collectorNumber.numerator,
                section: deckCard.section
            ))
        }
        lines.append(contentsOf: deck.unresolvedImportLines)
        return DeckSharePayload(deckName: deck.name, lines: lines)
    }

    public func encode(_ payload: DeckSharePayload) throws -> DeckShareEncoded {
        try validate(payload)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = try encoder.encode(payload)
        guard let compressed = try? (json as NSData).compressed(using: .zlib) as Data else {
            throw DeckShareCodecError.compressionFailed
        }
        let body = Self.base64URLEncode(compressed)
        let text = "\(Self.prefix)\(payload.version).\(body).\(Self.checksumHex(compressed))"
        return DeckShareEncoded(
            text: text,
            characterCount: text.count,
            fitsQRCode: text.count <= DeckSharePayload.qrCharacterLimit
        )
    }

    public func decode(_ text: String) throws -> DeckSharePayload {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= DeckSharePayload.maxEncodedCharacters else {
            throw DeckShareCodecError.payloadTooLarge(limit: DeckSharePayload.maxEncodedCharacters)
        }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[0].hasPrefix(Self.prefix) else {
            throw DeckShareCodecError.malformedPayload
        }
        guard let version = Int(parts[0].dropFirst(Self.prefix.count)) else {
            throw DeckShareCodecError.malformedPayload
        }
        guard version == DeckSharePayload.currentVersion else {
            throw DeckShareCodecError.unsupportedVersion(version)
        }
        guard let compressed = Self.base64URLDecode(parts[1]) else {
            throw DeckShareCodecError.malformedPayload
        }
        guard Self.checksumHex(compressed) == parts[2].lowercased() else {
            throw DeckShareCodecError.checksumMismatch
        }
        guard let json = try? (compressed as NSData).decompressed(using: .zlib) as Data,
              json.count <= 200_000 else {
            throw DeckShareCodecError.malformedPayload
        }
        let payload: DeckSharePayload
        do {
            payload = try JSONDecoder().decode(DeckSharePayload.self, from: json)
        } catch {
            throw DeckShareCodecError.malformedPayload
        }
        guard payload.version == DeckSharePayload.currentVersion else {
            throw DeckShareCodecError.unsupportedVersion(payload.version)
        }
        try validate(payload)
        return payload
    }

    private func validate(_ payload: DeckSharePayload) throws {
        guard !payload.lines.isEmpty else { throw DeckShareCodecError.emptyDeck }
        guard payload.lines.count <= DeckSharePayload.maxLines else {
            throw DeckShareCodecError.tooManyLines(count: payload.lines.count, limit: DeckSharePayload.maxLines)
        }
        guard payload.deckName.count <= DeckSharePayload.maxNameCharacters,
              Self.isSingleLine(payload.deckName) else {
            throw DeckShareCodecError.nameTooLong(limit: DeckSharePayload.maxNameCharacters)
        }
        for (index, line) in payload.lines.enumerated() {
            // Fields are rendered into plain decklist text on receipt, so
            // a newline/control character in any of them would inject
            // extra decklist lines. Set code and collector number are
            // single tokens in that text: non-empty, no whitespace at all.
            guard (1...60).contains(line.quantity),
                  Self.isSingleLine(line.name),
                  !line.name.trimmingCharacters(in: .whitespaces).isEmpty,
                  line.name.count <= 120,
                  Self.isSingleToken(line.setCode), line.setCode.count <= 12,
                  Self.isSingleToken(line.collectorNumber),
                  line.collectorNumber.count <= 12 else {
                throw DeckShareCodecError.invalidQuantity(lineIndex: index)
            }
        }
    }

    /// No newline or control characters (tab included): the value must
    /// stay on the one decklist line it is rendered into.
    private static func isSingleLine(_ value: String) -> Bool {
        value.unicodeScalars.allSatisfy {
            !CharacterSet.controlCharacters.contains($0)
                && !CharacterSet.newlines.contains($0)
        }
    }

    private static func isSingleToken(_ value: String) -> Bool {
        !value.isEmpty
            && value.unicodeScalars.allSatisfy {
                !CharacterSet.whitespacesAndNewlines.contains($0)
                    && !CharacterSet.controlCharacters.contains($0)
            }
    }

    // MARK: - Base64URL + CRC32 (deterministic, dependency-free)

    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func base64URLDecode(_ text: String) -> Data? {
        var base64 = text
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder != 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: base64)
    }

    static func checksumHex(_ data: Data) -> String {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1
            }
        }
        return String(format: "%08x", crc ^ 0xFFFF_FFFF)
    }
}
