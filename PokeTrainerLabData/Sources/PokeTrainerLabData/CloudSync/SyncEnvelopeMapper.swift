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
        let payload = OwnershipPayload(variantID: ownership.variantID, copiesCount: ownership.copiesCount)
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
            updatedAt: envelope.updatedAt
        )
    }

    static func profile(from envelope: SyncRecordEnvelope) throws -> UserProfile {
        try decoder.decode(UserProfile.self, from: envelope.payload)
    }
}
