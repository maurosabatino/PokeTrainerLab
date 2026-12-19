import Foundation
import PokeTrainerLabDomain

/// Entity <-> `SyncRecordEnvelope` mapping. Payloads are deterministic JSON
/// (sorted keys) so the same entity encodes to the same bytes on every
/// device; the engine hashes payloads to detect edits since the last sync.
///
/// Ownership payload deliberately excludes `updatedAt`: the envelope carries
/// the timestamp, and a re-save with the same count must not look like a
/// content change.
enum SyncEnvelopeMapper {
    private struct OwnershipPayload: Codable, Equatable {
        let variantID: String
        let copiesCount: Int
        let copiesByLanguage: [String: Int]?
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    private static let decoder = JSONDecoder()

    /// FNV-1a 64-bit, same family as `DeckVariant.contentHash`.
    /// Change detection only, not cryptographic.
    static func payloadHash(_ payload: Data) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in payload {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }

    // MARK: - Encode (entity -> envelope, timestamp resolved by the engine)

    static func envelope(deck: Deck, updatedAt: Date) throws -> SyncRecordEnvelope {
        SyncRecordEnvelope(
            kind: .deck, recordID: deck.id.uuidString,
            updatedAt: updatedAt, payload: try encoder.encode(deck)
        )
    }

    static func envelope(variant: DeckVariant, updatedAt: Date) throws -> SyncRecordEnvelope {
        SyncRecordEnvelope(
            kind: .deckVariant, recordID: variant.id.uuidString,
            updatedAt: updatedAt, payload: try encoder.encode(variant)
        )
    }

    static func envelope(note: DeckNote, updatedAt: Date) throws -> SyncRecordEnvelope {
        SyncRecordEnvelope(
            kind: .deckNote, recordID: note.deckID.uuidString,
            updatedAt: updatedAt, payload: try encoder.encode(note)
        )
    }

    static func envelope(match: MatchRecord, updatedAt: Date) throws -> SyncRecordEnvelope {
        SyncRecordEnvelope(
            kind: .match, recordID: match.id.uuidString,
            updatedAt: updatedAt, payload: try encoder.encode(match)
        )
    }

    static func envelope(assessment: MatchupEntry, updatedAt: Date) throws -> SyncRecordEnvelope {
        SyncRecordEnvelope(
            kind: .matchupAssessment, recordID: assessment.id.uuidString,
            updatedAt: updatedAt, payload: try encoder.encode(assessment)
        )
    }

    static func envelope(ownership: CardOwnership, updatedAt: Date) throws -> SyncRecordEnvelope {
        let payload = OwnershipPayload(
            variantID: ownership.variantID, copiesCount: ownership.copiesCount,
            copiesByLanguage: ownership.copiesByLanguage.isEmpty ? nil : ownership.copiesByLanguage
        )
        return SyncRecordEnvelope(
            kind: .ownership, recordID: ownership.variantID,
            updatedAt: updatedAt, payload: try encoder.encode(payload)
        )
    }

    static func envelope(profile: UserProfile, updatedAt: Date) throws -> SyncRecordEnvelope {
        SyncRecordEnvelope(
            kind: .profile, recordID: "profile",
            updatedAt: updatedAt, payload: try encoder.encode(profile)
        )
    }

    // MARK: - Decode (envelope -> entity)

    static func deck(from envelope: SyncRecordEnvelope) throws -> Deck {
        try decoder.decode(Deck.self, from: envelope.payload)
    }

    static func variant(from envelope: SyncRecordEnvelope) throws -> DeckVariant {
        try decoder.decode(DeckVariant.self, from: envelope.payload)
    }

    static func note(from envelope: SyncRecordEnvelope) throws -> DeckNote {
        try decoder.decode(DeckNote.self, from: envelope.payload)
    }

    static func match(from envelope: SyncRecordEnvelope) throws -> MatchRecord {
        try decoder.decode(MatchRecord.self, from: envelope.payload)
    }

    static func assessment(from envelope: SyncRecordEnvelope) throws -> MatchupEntry {
        try decoder.decode(MatchupEntry.self, from: envelope.payload)
    }

    static func ownership(from envelope: SyncRecordEnvelope) throws -> CardOwnership {
        let payload = try decoder.decode(OwnershipPayload.self, from: envelope.payload)
        return CardOwnership(
            variantID: payload.variantID,
            copiesCount: payload.copiesCount,
            copiesByLanguage: payload.copiesByLanguage ?? [:],
            updatedAt: envelope.updatedAt
        )
    }

    static func profile(from envelope: SyncRecordEnvelope) throws -> UserProfile {
        try decoder.decode(UserProfile.self, from: envelope.payload)
    }

    // MARK: - Remote envelope validation

    /// Outcome of validating one remote envelope before merge/apply.
    /// An invalid record is isolated by the engine: it is neither
    /// applied nor pushed over, and it never blocks the other records
    /// (one corrupt or future-format cloud record must not brick sync
    /// forever, and must not be silently destroyed either).
    enum Validation {
        case valid(SyncRecordEnvelope)
        case invalid(reason: String)
    }

    // Bounds mirror the backup-restore validation
    // (`BackupSerializer.decodeBackup`): generous for a real library,
    // small enough that a corrupt/hostile record cannot exhaust
    // memory or poison computed counts.
    private enum Limits {
        static let payloadBytes = 4 * 1024 * 1024
        static let recordIDLength = 200
        static let identifierLength = 200
        static let nameLength = 500
        static let shortTextLength = 500
        static let noteBodyLength = 100_000
        static let notesLength = 10_000
        static let battleLogLength = 500_000
        static let deckCards = 500
        static let variantEntries = 500
        static let quantity = 100
        static let copiesCount = 1_000_000
    }

    /// Canonical `SyncRecordEnvelope.id` for a kind/recordID pair:
    /// UUID record IDs are upper-cased (the form `uuidString`
    /// produces), everything else is used verbatim. Protection sets
    /// keyed by this form match local records even when the remote
    /// recordID arrived in a different UUID case.
    static func canonicalID(kind: SyncRecordKind, recordID: String) -> String {
        "\(kind.rawValue):\(canonicalRecordID(kind: kind, recordID: recordID))"
    }

    static func canonicalRecordID(kind: SyncRecordKind, recordID: String) -> String {
        switch kind {
        case .deck, .deckVariant, .deckNote, .match, .matchupAssessment:
            return UUID(uuidString: recordID)?.uuidString ?? recordID
        case .ownership, .profile:
            return recordID
        }
    }

    /// Validates a remote envelope and returns the form the engine may
    /// merge: payload ID must equal `recordID`, quantities and string
    /// lengths must be in bounds, and future timestamps (envelope and
    /// entity) are clamped to `now` so a skewed clock on another
    /// device cannot win every future conflict. Clamping an entity
    /// timestamp re-encodes the payload, so the clamped value is what
    /// gets applied, pushed back, and hashed into sync state.
    static func validated(_ envelope: SyncRecordEnvelope, now: Date) -> Validation {
        guard !envelope.recordID.isEmpty,
              envelope.recordID.count <= Limits.recordIDLength else {
            return .invalid(reason: "recordID length out of bounds")
        }
        guard envelope.payload.count <= Limits.payloadBytes else {
            return .invalid(reason: "payload too large")
        }
        // Envelope stamps: never in the future. A tombstone's
        // effective stamp is at least its deletion time, so a
        // deletion cannot lose to the live record it deleted merely
        // because `updatedAt` was left stale.
        var updatedAt = min(envelope.updatedAt, now)
        var deletedAt = envelope.deletedAt.map { min($0, now) }
        if let deleted = deletedAt {
            updatedAt = max(updatedAt, deleted)
        }
        let recordID = canonicalRecordID(kind: envelope.kind, recordID: envelope.recordID)

        if envelope.isTombstone {
            // Tombstones carry no payload; anything present is
            // stripped rather than trusted. The recordID shape must
            // still be one this kind can delete.
            guard isWellFormedRecordID(kind: envelope.kind, recordID: recordID) else {
                return .invalid(reason: "tombstone recordID malformed")
            }
            return .valid(SyncRecordEnvelope(
                kind: envelope.kind, recordID: recordID,
                updatedAt: updatedAt, deletedAt: deletedAt, payload: Data()
            ))
        }
        deletedAt = nil

        do {
            let payload: Data
            switch envelope.kind {
            case .deck:
                let deck = try deck(from: envelope)
                guard deck.id.uuidString == recordID else {
                    return .invalid(reason: "deck payload id != recordID")
                }
                guard deck.name.count <= Limits.nameLength,
                      deck.cards.count <= Limits.deckCards,
                      deck.unresolvedImportLines.count <= Limits.deckCards,
                      deck.cards.allSatisfy(isValidDeckCard),
                      deck.unresolvedImportLines.allSatisfy(isValidImportLine) else {
                    return .invalid(reason: "deck contents out of bounds")
                }
                payload = envelope.payload
            case .deckVariant:
                let variant = try variant(from: envelope)
                guard variant.id.uuidString == recordID else {
                    return .invalid(reason: "variant payload id != recordID")
                }
                guard variant.name.count <= Limits.nameLength,
                      (variant.notes?.count ?? 0) <= Limits.notesLength,
                      variant.contentHash.count <= Limits.identifierLength,
                      variant.entries.count <= Limits.variantEntries,
                      variant.entries.allSatisfy({
                          (0...Limits.quantity).contains($0.quantity)
                              && !$0.deckLimitID.isEmpty
                              && $0.deckLimitID.count <= Limits.identifierLength
                      }) else {
                    return .invalid(reason: "variant contents out of bounds")
                }
                if variant.createdAt > now || (variant.archivedAt ?? now) > now {
                    let clamped = DeckVariant(
                        id: variant.id, deckID: variant.deckID, name: variant.name,
                        notes: variant.notes, createdAt: min(variant.createdAt, now),
                        entries: variant.entries, parentVariantID: variant.parentVariantID,
                        archivedAt: variant.archivedAt.map { min($0, now) },
                        isCurrent: variant.isCurrent
                    )
                    payload = try encoder.encode(clamped)
                } else {
                    payload = envelope.payload
                }
            case .deckNote:
                var note = try note(from: envelope)
                guard note.deckID.uuidString == recordID else {
                    return .invalid(reason: "note payload deckID != recordID")
                }
                guard note.title.count <= Limits.shortTextLength,
                      note.body.count <= Limits.noteBodyLength else {
                    return .invalid(reason: "note contents out of bounds")
                }
                if note.updatedAt > now {
                    note.updatedAt = now
                    payload = try encoder.encode(note)
                } else {
                    payload = envelope.payload
                }
            case .match:
                let match = try match(from: envelope)
                guard match.id.uuidString == recordID else {
                    return .invalid(reason: "match payload id != recordID")
                }
                guard match.opponentArchetype.name.count <= Limits.identifierLength,
                      (match.event?.count ?? 0) <= Limits.shortTextLength,
                      (match.notes?.count ?? 0) <= Limits.notesLength,
                      (match.battleLog?.count ?? 0) <= Limits.battleLogLength,
                      (match.battleLogHash?.count ?? 0) <= Limits.identifierLength else {
                    return .invalid(reason: "match contents out of bounds")
                }
                if match.playedAt > now {
                    let clamped = MatchRecord(
                        id: match.id, deckID: match.deckID,
                        deckVariantID: match.deckVariantID,
                        opponentArchetype: match.opponentArchetype,
                        outcome: match.outcome, event: match.event,
                        format: match.format, playedAt: now,
                        wentFirst: match.wentFirst, notes: match.notes,
                        battleLog: match.battleLog, battleLogHash: match.battleLogHash
                    )
                    payload = try encoder.encode(clamped)
                } else {
                    payload = envelope.payload
                }
            case .matchupAssessment:
                var assessment = try assessment(from: envelope)
                guard assessment.id.uuidString == recordID else {
                    return .invalid(reason: "assessment payload id != recordID")
                }
                guard assessment.opponentArchetype.name.count <= Limits.identifierLength,
                      (assessment.notes?.count ?? 0) <= Limits.notesLength else {
                    return .invalid(reason: "assessment contents out of bounds")
                }
                if assessment.updatedAt > now {
                    assessment.updatedAt = now
                    payload = try encoder.encode(assessment)
                } else {
                    payload = envelope.payload
                }
            case .ownership:
                // Decode the raw payload: `CardOwnership` clamps a
                // negative count to zero, which would hide exactly
                // the corruption validation exists to catch.
                let raw = try decoder.decode(OwnershipPayload.self, from: envelope.payload)
                guard raw.variantID == recordID else {
                    return .invalid(reason: "ownership payload variantID != recordID")
                }
                let languageMap = raw.copiesByLanguage ?? [:]
                guard languageMap.count <= 16,
                      languageMap.allSatisfy({
                          $0.key.count <= 16 && (0...Limits.copiesCount).contains($0.value)
                      }) else {
                    return .invalid(reason: "ownership copiesByLanguage out of bounds")
                }
                guard (0...Limits.copiesCount).contains(raw.copiesCount) else {
                    return .invalid(reason: "ownership copiesCount out of bounds")
                }
                payload = envelope.payload
            case .profile:
                let profile = try profile(from: envelope)
                guard recordID == "profile" else {
                    return .invalid(reason: "profile recordID != profile")
                }
                guard profile.displayName.count <= Limits.nameLength,
                      !profile.appLanguage.isEmpty,
                      profile.appLanguage.count <= 50,
                      profile.cardLanguage.identifier.count <= 50 else {
                    return .invalid(reason: "profile contents out of bounds")
                }
                payload = envelope.payload
            }
            return .valid(SyncRecordEnvelope(
                kind: envelope.kind, recordID: recordID,
                updatedAt: updatedAt, deletedAt: deletedAt, payload: payload
            ))
        } catch {
            return .invalid(reason: "payload does not decode: \(error)")
        }
    }

    private static func isWellFormedRecordID(kind: SyncRecordKind, recordID: String) -> Bool {
        switch kind {
        case .deck, .deckVariant, .deckNote, .match, .matchupAssessment:
            return UUID(uuidString: recordID) != nil
        case .ownership:
            return !recordID.isEmpty
        case .profile:
            return recordID == "profile"
        }
    }

    private static func isValidDeckCard(_ card: DeckCard) -> Bool {
        (0...Limits.quantity).contains(card.quantity)
            && !card.variantID.isEmpty
            && card.variantID.count <= Limits.identifierLength
            && card.functionalCardID.count <= Limits.identifierLength
            && card.deckLimitID.count <= Limits.identifierLength
    }

    private static func isValidImportLine(_ line: DeckImportLine) -> Bool {
        (0...Limits.quantity).contains(line.quantity)
            && line.name.count <= Limits.nameLength
            && line.setCode.count <= 50
            && line.collectorNumber.count <= 50
    }
}
