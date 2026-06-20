import Foundation

public enum RotationSeverity: String, Sendable, Hashable, Codable, CaseIterable {
    /// Already rotated out — illegal in the targeted format right now.
    case rotated
    /// Will rotate at the next announced rotation point. Warning, not blocker.
    case rotatingSoon
}

/// A single card in a deck that is (or will be) outside Standard legality.
public struct CardRotationAlert: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let deckID: Deck.ID
    public let variantID: PokemonCard.ID
    public let deckLimitID: String
    public let cardName: String
    public let regulationMark: String?
    public let severity: RotationSeverity

    public init(
        id: UUID = UUID(),
        deckID: Deck.ID,
        variantID: PokemonCard.ID,
        deckLimitID: String,
        cardName: String,
        regulationMark: String?,
        severity: RotationSeverity
    ) {
        self.id = id
        self.deckID = deckID
        self.variantID = variantID
        self.deckLimitID = deckLimitID
        self.cardName = cardName
        self.regulationMark = regulationMark
        self.severity = severity
    }
}

/// Rotation outcome for an entire deck. `alerts` is grouped per-card; the
/// computed properties make it cheap for the UI to render summary chips.
public struct DeckRotationReport: Sendable, Hashable, Codable {
    public let deckID: Deck.ID
    public let alerts: [CardRotationAlert]

    public init(deckID: Deck.ID, alerts: [CardRotationAlert]) {
        self.deckID = deckID
        self.alerts = alerts
    }

    public var rotatedCount: Int {
        alerts.filter { $0.severity == .rotated }.count
    }

    public var rotatingSoonCount: Int {
        alerts.filter { $0.severity == .rotatingSoon }.count
    }

    public var hasBlockingIssues: Bool { rotatedCount > 0 }
}
