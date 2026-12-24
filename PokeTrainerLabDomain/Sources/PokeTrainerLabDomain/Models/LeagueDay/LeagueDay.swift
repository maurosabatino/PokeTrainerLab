import Foundation

// MARK: - Tournament mode (v1.3 Giorno lega)

public enum LeagueDaySessionStatus: String, Sendable, Hashable, Codable, CaseIterable {
    case active
    case completed
}

/// One round of a league/tournament day, entered by hand between rounds.
/// `outcome == nil` means the pairing is known but the result is not yet
/// recorded; nothing is invented for a round still to play.
public struct LeagueDayRound: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public var number: Int
    /// Table / pairing note exactly as announced (e.g. "12", "Tavolo 4").
    public var tableNote: String?
    public var opponentName: String?
    public var opponentArchetype: String
    public var outcome: MatchOutcome?
    public var wentFirst: Bool?
    public var notes: String?
    /// Match-tracker record this round feeds, once a result exists.
    /// Kept so editing the result updates the same record instead of
    /// duplicating statistics.
    public var matchRecordID: UUID?
    public var recordedAt: Date?

    public init(
        id: UUID = UUID(),
        number: Int,
        tableNote: String? = nil,
        opponentName: String? = nil,
        opponentArchetype: String = "",
        outcome: MatchOutcome? = nil,
        wentFirst: Bool? = nil,
        notes: String? = nil,
        matchRecordID: UUID? = nil,
        recordedAt: Date? = nil
    ) {
        self.id = id
        self.number = max(1, number)
        self.tableNote = tableNote
        self.opponentName = opponentName
        self.opponentArchetype = opponentArchetype
        self.outcome = outcome
        self.wentFirst = wentFirst
        self.notes = notes
        self.matchRecordID = matchRecordID
        self.recordedAt = recordedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, number, tableNote, opponentName, opponentArchetype
        case outcome, wentFirst, notes, matchRecordID, recordedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        number = max(1, try container.decodeIfPresent(Int.self, forKey: .number) ?? 1)
        tableNote = try container.decodeIfPresent(String.self, forKey: .tableNote)
        opponentName = try container.decodeIfPresent(String.self, forKey: .opponentName)
        opponentArchetype = try container.decodeIfPresent(String.self, forKey: .opponentArchetype) ?? ""
        outcome = try container.decodeIfPresent(MatchOutcome.self, forKey: .outcome)
        wentFirst = try container.decodeIfPresent(Bool.self, forKey: .wentFirst)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        matchRecordID = try container.decodeIfPresent(UUID.self, forKey: .matchRecordID)
        recordedAt = try container.decodeIfPresent(Date.self, forKey: .recordedAt)
    }
}

/// One event day played with a locked deck variant.
///
/// The variant is locked at start: `deckID`, `deckVariantID`,
/// `variantName` and `variantContentHash` are immutable snapshots, so
/// editing the deck (or creating a newer variant) during/after the day
/// never rewrites what was actually played. There is deliberately no
/// API to re-point a session at another variant.
public struct LeagueDaySession: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    /// Personal-calendar event this day was started from, when any.
    public let personalEventID: UUID?
    public var title: String
    public let deckID: Deck.ID
    public var deckName: String
    public let deckVariantID: DeckVariant.ID
    public let variantName: String
    public let variantContentHash: String
    public var format: DeckFormat
    public var status: LeagueDaySessionStatus
    public let startedAt: Date
    public var endedAt: Date?
    public var rounds: [LeagueDayRound]
    public var finalPlacement: Int?
    public var notes: String?
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        personalEventID: UUID? = nil,
        title: String,
        deckID: Deck.ID,
        deckName: String,
        deckVariantID: DeckVariant.ID,
        variantName: String,
        variantContentHash: String,
        format: DeckFormat = .standard,
        status: LeagueDaySessionStatus = .active,
        startedAt: Date = Date(),
        endedAt: Date? = nil,
        rounds: [LeagueDayRound] = [],
        finalPlacement: Int? = nil,
        notes: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.personalEventID = personalEventID
        self.title = title
        self.deckID = deckID
        self.deckName = deckName
        self.deckVariantID = deckVariantID
        self.variantName = variantName
        self.variantContentHash = variantContentHash
        self.format = format
        self.status = status
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.rounds = rounds.sorted { $0.number < $1.number }
        self.finalPlacement = finalPlacement.flatMap { $0 > 0 ? $0 : nil }
        self.notes = notes
        self.updatedAt = updatedAt
    }

    public var isActive: Bool { status == .active }

    /// Next round number to offer: one past the highest recorded round.
    public var nextRoundNumber: Int {
        (rounds.map(\.number).max() ?? 0) + 1
    }

    private enum CodingKeys: String, CodingKey {
        case id, personalEventID, title, deckID, deckName, deckVariantID
        case variantName, variantContentHash, format, status, startedAt
        case endedAt, rounds, finalPlacement, notes, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        personalEventID = try container.decodeIfPresent(UUID.self, forKey: .personalEventID)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        deckID = try container.decode(Deck.ID.self, forKey: .deckID)
        deckName = try container.decodeIfPresent(String.self, forKey: .deckName) ?? ""
        deckVariantID = try container.decode(DeckVariant.ID.self, forKey: .deckVariantID)
        variantName = try container.decodeIfPresent(String.self, forKey: .variantName) ?? ""
        variantContentHash = try container.decodeIfPresent(String.self, forKey: .variantContentHash) ?? ""
        // Unknown/future raw values degrade to a safe default instead of
        // making the whole local store unreadable.
        let formatRaw = try container.decodeIfPresent(String.self, forKey: .format)
        format = formatRaw.flatMap(DeckFormat.init(rawValue:)) ?? .standard
        let statusRaw = try container.decodeIfPresent(String.self, forKey: .status)
        status = statusRaw.flatMap(LeagueDaySessionStatus.init(rawValue:)) ?? .active
        startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt) ?? Date(timeIntervalSince1970: 0)
        endedAt = try container.decodeIfPresent(Date.self, forKey: .endedAt)
        rounds = (try container.decodeIfPresent([LeagueDayRound].self, forKey: .rounds) ?? [])
            .sorted { $0.number < $1.number }
        finalPlacement = try container.decodeIfPresent(Int.self, forKey: .finalPlacement)
            .flatMap { $0 > 0 ? $0 : nil }
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? startedAt
    }
}

/// End-of-day (or running) summary of a session. Points use the usual
/// 3/1/0 Swiss scoring; pending rounds count for nothing.
public struct LeagueDaySummary: Sendable, Hashable {
    public let wins: Int
    public let losses: Int
    public let ties: Int
    public let pendingRounds: Int
    /// Record per opponent archetype label, most played first.
    public let archetypeRecords: [LeagueDayArchetypeRecord]

    public init(
        wins: Int, losses: Int, ties: Int, pendingRounds: Int,
        archetypeRecords: [LeagueDayArchetypeRecord]
    ) {
        self.wins = wins
        self.losses = losses
        self.ties = ties
        self.pendingRounds = pendingRounds
        self.archetypeRecords = archetypeRecords
    }

    public var playedRounds: Int { wins + losses + ties }
    public var points: Int { wins * 3 + ties }
    /// "3-1-1" in W-L-T order, the way players quote a record.
    public var recordText: String { "\(wins)-\(losses)-\(ties)" }
}

public struct LeagueDayArchetypeRecord: Sendable, Hashable, Identifiable {
    public var id: String { archetype }
    public let archetype: String
    public let wins: Int
    public let losses: Int
    public let ties: Int

    public init(archetype: String, wins: Int, losses: Int, ties: Int) {
        self.archetype = archetype
        self.wins = wins
        self.losses = losses
        self.ties = ties
    }

    public var played: Int { wins + losses + ties }
    public var recordText: String { "\(wins)-\(losses)-\(ties)" }
}

// MARK: - Championship Points (manual season register)

public enum ChampionshipEventType: String, Sendable, Hashable, Codable, CaseIterable {
    case leagueChallenge
    case leagueCup
    case regional
    case specialEvent
    case international
    case worlds
    case other
}

/// One manually entered Championship Points result. The app never reads
/// official player accounts and never claims this register matches the
/// official record; points are whatever the player typed.
public struct ChampionshipPointsEntry: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    /// Season label as the player writes it (e.g. "2025-26"). Free text:
    /// season boundaries are an official-calendar fact the app does not
    /// guess.
    public var season: String
    public var date: Date
    public var eventType: ChampionshipEventType
    public var eventName: String
    public var placement: Int?
    public var points: Int
    /// League-day session this entry came from, when linked.
    public var leagueDaySessionID: UUID?
    public var notes: String?

    public init(
        id: UUID = UUID(),
        season: String,
        date: Date = Date(),
        eventType: ChampionshipEventType = .leagueCup,
        eventName: String,
        placement: Int? = nil,
        points: Int,
        leagueDaySessionID: UUID? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.season = season
        self.date = date
        self.eventType = eventType
        self.eventName = eventName
        self.placement = placement.flatMap { $0 > 0 ? $0 : nil }
        self.points = max(0, points)
        self.leagueDaySessionID = leagueDaySessionID
        self.notes = notes
    }

    private enum CodingKeys: String, CodingKey {
        case id, season, date, eventType, eventName, placement, points
        case leagueDaySessionID, notes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        season = try container.decodeIfPresent(String.self, forKey: .season) ?? ""
        date = try container.decodeIfPresent(Date.self, forKey: .date) ?? Date(timeIntervalSince1970: 0)
        let typeRaw = try container.decodeIfPresent(String.self, forKey: .eventType)
        eventType = typeRaw.flatMap(ChampionshipEventType.init(rawValue:)) ?? .other
        eventName = try container.decodeIfPresent(String.self, forKey: .eventName) ?? ""
        placement = try container.decodeIfPresent(Int.self, forKey: .placement)
            .flatMap { $0 > 0 ? $0 : nil }
        points = max(0, try container.decodeIfPresent(Int.self, forKey: .points) ?? 0)
        leagueDaySessionID = try container.decodeIfPresent(UUID.self, forKey: .leagueDaySessionID)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
    }
}

public struct ChampionshipSeasonTotal: Sendable, Hashable, Identifiable {
    public var id: String { season }
    public let season: String
    public let totalPoints: Int
    public let eventCount: Int
    public let bestPlacement: Int?

    public init(season: String, totalPoints: Int, eventCount: Int, bestPlacement: Int?) {
        self.season = season
        self.totalPoints = totalPoints
        self.eventCount = eventCount
        self.bestPlacement = bestPlacement
    }
}

// MARK: - Lent / borrowed cards

public enum CardLoanDirection: String, Sendable, Hashable, Codable, CaseIterable {
    /// My copies are with someone else: still owned, not available.
    case lentOut
    /// Someone else's copies are with me: available, never owned.
    case borrowedIn
}

/// Cards lent out or borrowed in, keyed on the physical printing
/// (`variantID`) with the functional `deckLimitID` denormalized so gap
/// analysis stays correct even if the catalog row later disappears.
/// Partial returns are first-class: `returnedQuantity` only ever moves
/// between 0 and `quantity`.
public struct CardLoan: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public var direction: CardLoanDirection
    public let variantID: String
    public let deckLimitID: String
    /// Card name snapshot for display when the catalog is unavailable.
    public var cardName: String
    public var quantity: Int
    public var returnedQuantity: Int
    /// Who has my cards (lent out) or whose cards I have (borrowed in).
    public var counterparty: String
    /// Deck/event the loan is for, free text.
    public var purpose: String?
    public var deckID: Deck.ID?
    public var lentAt: Date
    public var expectedReturnAt: Date?
    public var returnedAt: Date?
    public var notes: String?

    public init(
        id: UUID = UUID(),
        direction: CardLoanDirection,
        variantID: String,
        deckLimitID: String,
        cardName: String,
        quantity: Int,
        returnedQuantity: Int = 0,
        counterparty: String,
        purpose: String? = nil,
        deckID: Deck.ID? = nil,
        lentAt: Date = Date(),
        expectedReturnAt: Date? = nil,
        returnedAt: Date? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.direction = direction
        self.variantID = variantID
        self.deckLimitID = deckLimitID
        self.cardName = cardName
        self.quantity = max(1, quantity)
        self.returnedQuantity = min(max(0, returnedQuantity), self.quantity)
        self.counterparty = counterparty
        self.purpose = purpose
        self.deckID = deckID
        self.lentAt = lentAt
        self.expectedReturnAt = expectedReturnAt
        self.returnedAt = self.returnedQuantity >= self.quantity ? returnedAt : nil
        self.notes = notes
    }

    /// Copies still out (lent) or still to give back (borrowed).
    public var outstandingQuantity: Int {
        max(0, quantity - returnedQuantity)
    }

    public var isFullyReturned: Bool { outstandingQuantity == 0 }
    public var isPartiallyReturned: Bool {
        returnedQuantity > 0 && outstandingQuantity > 0
    }

    public func isOverdue(now: Date) -> Bool {
        guard outstandingQuantity > 0, let expectedReturnAt else { return false }
        return expectedReturnAt < now
    }

    /// Copy with the returned count moved to `value` (clamped), stamping
    /// or clearing `returnedAt` as the loan closes/reopens.
    public func settingReturnedQuantity(_ value: Int, now: Date) -> CardLoan {
        var copy = self
        copy.returnedQuantity = min(max(0, value), quantity)
        copy.returnedAt = copy.isFullyReturned ? (returnedAt ?? now) : nil
        return copy
    }

    private enum CodingKeys: String, CodingKey {
        case id, direction, variantID, deckLimitID, cardName, quantity
        case returnedQuantity, counterparty, purpose, deckID, lentAt
        case expectedReturnAt, returnedAt, notes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        let directionRaw = try container.decodeIfPresent(String.self, forKey: .direction)
        direction = directionRaw.flatMap(CardLoanDirection.init(rawValue:)) ?? .lentOut
        variantID = try container.decodeIfPresent(String.self, forKey: .variantID) ?? ""
        deckLimitID = try container.decodeIfPresent(String.self, forKey: .deckLimitID) ?? ""
        cardName = try container.decodeIfPresent(String.self, forKey: .cardName) ?? ""
        quantity = max(1, try container.decodeIfPresent(Int.self, forKey: .quantity) ?? 1)
        returnedQuantity = min(
            max(0, try container.decodeIfPresent(Int.self, forKey: .returnedQuantity) ?? 0),
            quantity
        )
        counterparty = try container.decodeIfPresent(String.self, forKey: .counterparty) ?? ""
        purpose = try container.decodeIfPresent(String.self, forKey: .purpose)
        deckID = try container.decodeIfPresent(Deck.ID.self, forKey: .deckID)
        lentAt = try container.decodeIfPresent(Date.self, forKey: .lentAt) ?? Date(timeIntervalSince1970: 0)
        expectedReturnAt = try container.decodeIfPresent(Date.self, forKey: .expectedReturnAt)
        returnedAt = returnedQuantity >= quantity
            ? try container.decodeIfPresent(Date.self, forKey: .returnedAt)
            : nil
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
    }
}
