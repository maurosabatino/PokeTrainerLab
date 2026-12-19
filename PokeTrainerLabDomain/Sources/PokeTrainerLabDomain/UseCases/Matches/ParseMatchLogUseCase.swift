import Foundation

public struct MatchLogTurn: Sendable, Equatable {
    public let number: Int
    public let player: String
    public let actions: [String]
    /// False for the newer bare "Name's Turn" headers, where `number` is the
    /// player's turn ordinal counted from the start of the copied log. If the
    /// log was copied mid-game that ordinal is not the real turn number.
    public let hasExplicitNumber: Bool

    public init(number: Int, player: String, actions: [String], hasExplicitNumber: Bool = true) {
        self.number = number
        self.player = player
        self.actions = actions
        self.hasExplicitNumber = hasExplicitNumber
    }

    public var prizesTaken: Int {
        actions.reduce(0) { total, line in
            guard let marker = line.range(of: " took ", options: .backwards) else { return total }
            let event = line[marker.upperBound...]
            if event == "a Prize card." { return total + 1 }
            let words = event.split(separator: " ")
            guard words.count == 3, words[1] == "Prize",
                  words[2] == "cards." || words[2] == "card.",
                  let count = Int(words[0]), (1...6).contains(count) else { return total }
            return total + count
        }
    }
}

/// What the setup section of a battle log says about one player. Every field
/// is extracted, never inferred: a missing line stays `nil`/empty.
public struct BattleLogPlayerSetup: Sendable, Equatable {
    public let player: String
    public let activePokemon: String?
    public let benchPokemon: [String]
    public let mulligans: Int
    /// Opening hand cards, only when the log lists them. The export names the
    /// copying player's hand; the opponent's is listed only after a mulligan
    /// reveal, which is not recorded here.
    public let openingHand: [String]?

    public init(
        player: String, activePokemon: String?, benchPokemon: [String],
        mulligans: Int, openingHand: [String]?
    ) {
        self.player = player
        self.activePokemon = activePokemon
        self.benchPokemon = benchPokemon
        self.mulligans = mulligans
        self.openingHand = openingHand
    }
}

public struct BattleLogPlayerSummary: Sendable, Equatable {
    public let player: String
    public let setup: BattleLogPlayerSetup
    public let wentFirst: Bool?
    public let turnsPlayed: Int
    public let prizesTaken: Int
    /// The player's own turn number when they took their first Prize, when
    /// the turn headers carry explicit numbers.
    public let firstPrizeTurn: Int?
    /// Distinct card names this player played, evolved into or attached.
    public let cardsPlayed: [String]

    public init(
        player: String, setup: BattleLogPlayerSetup, wentFirst: Bool?,
        turnsPlayed: Int, prizesTaken: Int, firstPrizeTurn: Int?, cardsPlayed: [String]
    ) {
        self.player = player
        self.setup = setup
        self.wentFirst = wentFirst
        self.turnsPlayed = turnsPlayed
        self.prizesTaken = prizesTaken
        self.firstPrizeTurn = firstPrizeTurn
        self.cardsPlayed = cardsPlayed
    }
}

/// Facts extracted from one English TCG Live battle log export. Anything the
/// log does not state stays `nil`: truncated copies and other languages
/// degrade to fewer facts, never to invented ones.
public struct BattleLogAnalysis: Sendable, Equatable {
    public let players: [BattleLogPlayerSummary]
    /// The copying player, identified by the named opening hand. `nil` when
    /// the log does not reveal it (truncated setup, other language).
    public let userPlayer: String?
    public let winner: String?
    public let outcomeForUser: MatchOutcome?
    public let hasSetup: Bool
    public let hasResult: Bool
    /// Lines matching no known English pattern. They are preserved verbatim
    /// in the parsed log; the count is a warning signal, not an error.
    public let unrecognizedLineCount: Int
    /// Hash of the normalized log text, for duplicate detection.
    public let logHash: String

    public init(
        players: [BattleLogPlayerSummary], userPlayer: String?, winner: String?,
        outcomeForUser: MatchOutcome?, hasSetup: Bool, hasResult: Bool,
        unrecognizedLineCount: Int, logHash: String
    ) {
        self.players = players
        self.userPlayer = userPlayer
        self.winner = winner
        self.outcomeForUser = outcomeForUser
        self.hasSetup = hasSetup
        self.hasResult = hasResult
        self.unrecognizedLineCount = unrecognizedLineCount
        self.logHash = logHash
    }

    public var userSummary: BattleLogPlayerSummary? {
        players.first { $0.player == userPlayer }
    }

    public var opponentSummary: BattleLogPlayerSummary? {
        guard userPlayer != nil else { return nil }
        return players.first { $0.player != userPlayer }
    }

    public var isTruncated: Bool { !hasSetup || !hasResult }
}

public struct ParsedMatchLog: Sendable, Equatable {
    public let setup: [String]
    public let turns: [MatchLogTurn]
    public let analysis: BattleLogAnalysis

    public init(setup: [String], turns: [MatchLogTurn], analysis: BattleLogAnalysis) {
        self.setup = setup
        self.turns = turns
        self.analysis = analysis
    }
}

/// Groups the English Battle Log export by its player-turn headers and
/// extracts setup/result facts. Unrecognized actions remain visible verbatim.
/// Patterns follow the public English export phrasing ("decided to go
/// first", "took a mulligan", "played X to the Active Spot", …); test
/// fixtures are synthetic until real exported logs are available.
public struct ParseMatchLogUseCase: Sendable {
    /// Hard cap on pasted/stored log text. A real TCG Live export is
    /// far smaller; anything past this is truncated before parsing,
    /// hashing or rendering so a hostile paste cannot exhaust memory
    /// or hang the editor. Matches the backup validation bound.
    public static let maxCharacters = 500_000

    public init() {}

    public static func capped(_ text: String) -> String {
        // Probe one character past the cap instead of counting a
        // potentially multi-MB paste end to end.
        let probe = text.prefix(maxCharacters + 1)
        return probe.count <= maxCharacters ? text : String(probe.prefix(maxCharacters))
    }

    /// Deterministic FNV-1a hash of the normalized log text (trimmed,
    /// whitespace-collapsed, lowercased lines). Not cryptographic: it only
    /// recognizes "the same log pasted twice".
    public static func logHash(for text: String) -> String {
        let normalized = capped(text).split(whereSeparator: \.isNewline)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased() }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in normalized.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(format: "%016llx", hash)
    }

    public func execute(_ text: String) -> ParsedMatchLog {
        let text = Self.capped(text)
        var setup: [String] = []
        var turns: [MatchLogTurn] = []
        var current: (number: Int, player: String, explicit: Bool)?
        var actions: [String] = []
        var bareTurnCounts: [String: Int] = [:]

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if let header = turnHeader(line) {
                if let current {
                    turns.append(MatchLogTurn(
                        number: current.number, player: current.player,
                        actions: actions, hasExplicitNumber: current.explicit
                    ))
                }
                if header.explicit {
                    current = (header.number, header.player, true)
                } else {
                    let ordinal = (bareTurnCounts[header.player] ?? 0) + 1
                    bareTurnCounts[header.player] = ordinal
                    current = (ordinal, header.player, false)
                }
                actions = []
            } else if current != nil {
                actions.append(line)
            } else if line != "Setup" {
                setup.append(line)
            }
        }
        if let current {
            turns.append(MatchLogTurn(
                number: current.number, player: current.player,
                actions: actions, hasExplicitNumber: current.explicit
            ))
        }
        let analysis = BattleLogAnalyzer().analyze(setup: setup, turns: turns, logHash: Self.logHash(for: text))
        return ParsedMatchLog(setup: setup, turns: turns, analysis: analysis)
    }

    private struct TurnHeader {
        let number: Int
        let player: String
        let explicit: Bool
    }

    private func turnHeader(_ line: String) -> TurnHeader? {
        let classicPrefix = "Turn #"
        if line.hasPrefix(classicPrefix), let separator = line.range(of: " - ") {
            let owner = line[separator.upperBound...]
            guard let player = Self.turnOwner(owner) else { return nil }
            let numberText = line[..<separator.lowerBound].dropFirst(classicPrefix.count)
                .trimmingCharacters(in: .whitespaces)
            guard let number = Int(numberText), number > 0 else { return nil }
            return TurnHeader(number: number, player: player, explicit: true)
        }
        if line.hasSuffix(")"), let separator = line.range(of: " (Turn ", options: .backwards) {
            guard let player = Self.turnOwner(line[..<separator.lowerBound]) else { return nil }
            let numberText = line[separator.upperBound...].dropLast().trimmingCharacters(in: .whitespaces)
            guard let number = Int(numberText), number > 0 else { return nil }
            return TurnHeader(number: number, player: player, explicit: true)
        }
        // Newer exports use a bare "Name's Turn" header without a number.
        if let player = Self.turnOwner(Substring(line)) {
            return TurnHeader(number: 0, player: player, explicit: false)
        }
        return nil
    }

    private static func turnOwner(_ text: Substring) -> String? {
        for suffix in ["'s Turn", "’s Turn"] where text.hasSuffix(suffix) {
            let player = text.dropLast(suffix.count).trimmingCharacters(in: .whitespaces)
            return player.isEmpty ? nil : player
        }
        return nil
    }
}
