import Foundation

/// Extracts setup, turn-order, Prize and result facts from a parsed English
/// battle log. Only lines matching known export phrasing contribute; the
/// rest are counted as unrecognized and left untouched in the raw log.
struct BattleLogAnalyzer {
    private struct PlayerDraft {
        var activePokemon: String?
        var benchPokemon: [String] = []
        var mulligans = 0
        var openingHand: [String]?
        var cardsPlayed: [String] = []
    }

    private struct Draft {
        var order: [String] = []
        var drafts: [String: PlayerDraft] = [:]
        var decider: (player: String, wentFirst: Bool)?
        var winner: String?
        var userConceded = false
        var userWon = false
        var hasSetup = false
        var lastOpeningDrawPlayer: String?
        var expectsHandList = false
        var unrecognized = 0

        mutating func draft(for player: String) -> PlayerDraft {
            if drafts[player] == nil {
                drafts[player] = PlayerDraft()
                order.append(player)
            }
            return drafts[player] ?? PlayerDraft()
        }
        mutating func update(_ player: String, _ change: (inout PlayerDraft) -> Void) {
            var value = draft(for: player)
            change(&value)
            drafts[player] = value
        }

        mutating func analyzeSetup(_ setup: [String]) {
            for line in setup {
                let clean = BattleLogAnalyzer.stripDetailPrefix(line)
                if line.hasPrefix("•") {
                    if expectsHandList, let player = lastOpeningDrawPlayer {
                        let cards = BattleLogAnalyzer.cardList(line)
                        update(player) { $0.openingHand = cards }
                    }
                    expectsHandList = false
                    continue
                }
                if clean.hasSuffix("drawn cards.") {
                    expectsHandList = true
                    continue
                }
                expectsHandList = false
                if let player = BattleLogAnalyzer.player(before: " decided to go first.", in: clean) {
                    decider = (player, true)
                    _ = draft(for: player)
                    hasSetup = true
                } else if let player = BattleLogAnalyzer.player(before: " decided to go second.", in: clean) {
                    decider = (player, false)
                    _ = draft(for: player)
                    hasSetup = true
                } else if let player = BattleLogAnalyzer.player(before: " drew 7 cards for the opening hand.", in: clean) {
                    _ = draft(for: player)
                    lastOpeningDrawPlayer = player
                    hasSetup = true
                } else if let player = BattleLogAnalyzer.player(before: " took a mulligan.", in: clean) {
                    update(player) { $0.mulligans += 1 }
                    hasSetup = true
                } else if let played = BattleLogAnalyzer.playedToBoard(clean) {
                    update(played.player) { value in
                        if played.isActive {
                            value.activePokemon = played.card
                        } else {
                            value.benchPokemon.append(played.card)
                        }
                        BattleLogAnalyzer.appendDistinct(played.card, to: &value.cardsPlayed)
                    }
                    hasSetup = true
                } else if BattleLogAnalyzer.isRecognized(clean) {
                    if let player = BattleLogAnalyzer.leadingPlayer(clean) { _ = draft(for: player) }
                } else {
                    unrecognized += 1
                }
            }
        }

        mutating func analyzeTurns(_ turns: [MatchLogTurn]) {
            for turn in turns {
                _ = draft(for: turn.player)
                for line in turn.actions {
                    let clean = BattleLogAnalyzer.stripDetailPrefix(line)
                    if clean.contains("You conceded.") {
                        userConceded = true
                        if let name = BattleLogAnalyzer.player(before: " wins.", in: clean) { winner = name }
                    } else if clean == "You win." {
                        userWon = true
                    } else if let name = BattleLogAnalyzer.player(before: " wins.", in: clean) {
                        winner = name
                    } else if let name = BattleLogAnalyzer.player(before: " conceded.", in: clean) {
                        winner = order.first { $0 != name }
                    } else if let played = BattleLogAnalyzer.playedCard(clean) {
                        update(played.player) { BattleLogAnalyzer.appendDistinct(played.card, to: &$0.cardsPlayed) }
                    } else if !BattleLogAnalyzer.isRecognized(clean) {
                        unrecognized += 1
                    }
                }
            }
        }
    }

    func analyze(setup: [String], turns: [MatchLogTurn], logHash: String) -> BattleLogAnalysis {
        var state = Draft()
        state.analyzeSetup(setup)
        state.analyzeTurns(turns)

        var winner = state.winner
        let userPlayer = state.order.first { state.drafts[$0]?.openingHand != nil }
        if winner == nil, state.userConceded, let userPlayer {
            winner = state.order.first { $0 != userPlayer }
        }
        if winner == nil, state.userWon {
            winner = userPlayer
        }
        let outcome: MatchOutcome? = if state.userConceded {
            .loss
        } else if state.userWon {
            .win
        } else if let winner, let userPlayer {
            winner == userPlayer ? .win : .loss
        } else {
            nil
        }

        let firstExplicitTurnPlayer = turns.first { $0.hasExplicitNumber && $0.number == 1 }?.player
        let summaries = state.order.map { player in
            let value = state.drafts[player] ?? PlayerDraft()
            let playerTurns = turns.filter { $0.player == player }
            let wentFirst: Bool? = if let decider = state.decider {
                player == decider.player ? decider.wentFirst : !decider.wentFirst
            } else if let firstExplicitTurnPlayer {
                player == firstExplicitTurnPlayer
            } else {
                nil
            }
            return BattleLogPlayerSummary(
                player: player,
                setup: BattleLogPlayerSetup(
                    player: player,
                    activePokemon: value.activePokemon,
                    benchPokemon: value.benchPokemon,
                    mulligans: value.mulligans,
                    openingHand: value.openingHand
                ),
                wentFirst: wentFirst,
                turnsPlayed: playerTurns.count,
                prizesTaken: playerTurns.reduce(0) { $0 + $1.prizesTaken },
                firstPrizeTurn: playerTurns.first { $0.hasExplicitNumber && $0.prizesTaken > 0 }?.number,
                cardsPlayed: value.cardsPlayed
            )
        }

        return BattleLogAnalysis(
            players: summaries,
            userPlayer: userPlayer,
            winner: winner,
            outcomeForUser: outcome,
            hasSetup: state.hasSetup,
            hasResult: winner != nil || outcome != nil,
            unrecognizedLineCount: state.unrecognized,
            logHash: logHash
        )
    }

    // MARK: - Line patterns

    private static func stripDetailPrefix(_ line: String) -> String {
        line.hasPrefix("- ") ? String(line.dropFirst(2)) : line
    }

    private static func player(before suffix: String, in line: String) -> String? {
        guard line.hasSuffix(suffix) else { return nil }
        // The result can share a line with the concession ("You conceded.
        // Sam wins."): only the last sentence names the player.
        let body = line.dropLast(suffix.count)
        let sentence = suffix == " wins." || suffix == " conceded."
            ? body.split(separator: ".").last ?? "" : body[...]
        let name = sentence.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { return nil }
        if suffix == " wins.", name.split(separator: " ").count > 2 { return nil }
        return name
    }

    private static func leadingPlayer(_ line: String) -> String? {
        for marker in [" chose ", " won the coin toss.", " drew "] {
            if let range = line.range(of: marker) {
                let name = line[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { return name }
            }
        }
        return nil
    }

    private struct PlayedCard {
        let player: String
        let card: String
        let isActive: Bool
    }

    private static func playedToBoard(_ line: String) -> PlayedCard? {
        for (suffix, isActive) in [(" to the Active Spot.", true), (" to the Bench.", false)] {
            guard line.hasSuffix(suffix) else { continue }
            let body = line.dropLast(suffix.count)
            guard let marker = body.range(of: " played ") else { return nil }
            let player = body[..<marker.lowerBound].trimmingCharacters(in: .whitespaces)
            let card = cleanCardName(String(body[marker.upperBound...]))
            guard !player.isEmpty, !card.isEmpty else { return nil }
            return PlayedCard(player: player, card: card, isActive: isActive)
        }
        return nil
    }

    /// Card names from turn actions: played, evolved into, attached, or
    /// drawn and immediately benched. Names only, never counts or targets.
    private static func playedCard(_ line: String) -> PlayedCard? {
        if let board = playedToBoard(line) { return board }
        if let marker = line.range(of: " drew "), let tail = line.range(of: " and played it to the Bench.") {
            let player = line[..<marker.lowerBound].trimmingCharacters(in: .whitespaces)
            let card = cleanCardName(String(line[marker.upperBound..<tail.lowerBound]))
            guard !player.isEmpty, !card.isEmpty, !card.hasSuffix("cards") else { return nil }
            return PlayedCard(player: player, card: card, isActive: false)
        }
        if let marker = line.range(of: " evolved "), let tail = line.range(of: " to ", range: marker.upperBound..<line.endIndex) {
            let player = line[..<marker.lowerBound].trimmingCharacters(in: .whitespaces)
            var card = String(line[tail.upperBound...])
            for suffix in [" in the Active Spot.", " on the Bench.", "."] where card.hasSuffix(suffix) {
                card = String(card.dropLast(suffix.count))
                break
            }
            let cleaned = cleanCardName(card)
            guard !player.isEmpty, !cleaned.isEmpty else { return nil }
            return PlayedCard(player: player, card: cleaned, isActive: false)
        }
        if let marker = line.range(of: " attached "), let tail = line.range(of: " to ", range: marker.upperBound..<line.endIndex) {
            let player = line[..<marker.lowerBound].trimmingCharacters(in: .whitespaces)
            let card = cleanCardName(String(line[marker.upperBound..<tail.lowerBound]))
            guard !player.isEmpty, !card.isEmpty else { return nil }
            return PlayedCard(player: player, card: card, isActive: false)
        }
        if line.hasSuffix("."), let marker = line.range(of: " played ") {
            let player = line[..<marker.lowerBound].trimmingCharacters(in: .whitespaces)
            let card = cleanCardName(String(line[marker.upperBound...].dropLast()))
            guard !player.isEmpty, !card.isEmpty, !card.contains(" to ") else { return nil }
            return PlayedCard(player: player, card: card, isActive: false)
        }
        return nil
    }

    /// Strips the optional "(set_number)" card-id prefix some exports include.
    private static func cleanCardName(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespaces)
        if name.hasPrefix("("), let close = name.firstIndex(of: ")") {
            name = String(name[name.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        }
        return name
    }

    private static func cardList(_ line: String) -> [String] {
        line.dropFirst().split(separator: ",")
            .map { cleanCardName(String($0)) }
            .filter { !$0.isEmpty }
    }

    private static func appendDistinct(_ card: String, to cards: inout [String]) {
        if !cards.contains(card) { cards.append(card) }
    }

    private static let recognizedFragments = [
        " chose ", " won the coin toss.", " drew ", " shuffled", " discarded",
        " took ", " used ", " attached ", " evolved ", " retreated ",
        " is now in the Active Spot.", " was Knocked Out", " flipped ",
        " ended their turn.", "Damage breakdown:", " damage", " revealed",
        "Cards revealed from Mulligan", "more card because", "Prize card",
        " was switched with ", " to become the Active Pokémon.", " checked ",
        " looked at ", " put ", " moved ", " healed ", " recovered ",
        " is now ", " took damage", " was discarded", " from the discard pile"
    ]

    private static func isRecognized(_ line: String) -> Bool {
        if line.hasPrefix("- ") || line.hasPrefix("•") { return true }
        return recognizedFragments.contains { line.contains($0) }
    }
}

/// One variant scored against the cards the user actually played in a log.
public struct BattleLogVariantCandidate: Sendable, Equatable {
    public let variantID: DeckVariant.ID
    public let matchedCards: [String]
    /// Played cards whose name matches no entry of this variant. A naming
    /// mismatch can cause false entries, so this ranks, never forces.
    public let unmatchedCards: [String]

    public init(variantID: DeckVariant.ID, matchedCards: [String], unmatchedCards: [String]) {
        self.variantID = variantID
        self.matchedCards = matchedCards
        self.unmatchedCards = unmatchedCards
    }
}

/// Ranks deck variants by compatibility with the cards played in a battle
/// log. `deckLimitID` ends with the canonical English card name, so played
/// English names can be matched against variant snapshots without the
/// catalog. Returns no candidates when the user player is unknown.
public struct ProposeVariantFromBattleLogUseCase: Sendable {
    public init() {}

    public func execute(analysis: BattleLogAnalysis, variants: [DeckVariant]) -> [BattleLogVariantCandidate] {
        guard let user = analysis.userSummary, !user.cardsPlayed.isEmpty else { return [] }
        let candidates = variants.map { variant in
            let entryNames = Set(variant.entries.map { Self.canonicalEntryName($0.deckLimitID) })
            var matched: [String] = []
            var unmatched: [String] = []
            for card in user.cardsPlayed {
                if entryNames.contains(Self.canonicalName(card)) {
                    matched.append(card)
                } else {
                    unmatched.append(card)
                }
            }
            return BattleLogVariantCandidate(
                variantID: variant.id, matchedCards: matched, unmatchedCards: unmatched
            )
        }
        let currentIDs = Set(variants.filter(\.isCurrent).map(\.id))
        return candidates.sorted { lhs, rhs in
            if lhs.unmatchedCards.count != rhs.unmatchedCards.count {
                return lhs.unmatchedCards.count < rhs.unmatchedCards.count
            }
            if lhs.matchedCards.count != rhs.matchedCards.count {
                return lhs.matchedCards.count > rhs.matchedCards.count
            }
            return currentIDs.contains(lhs.variantID) && !currentIDs.contains(rhs.variantID)
        }
    }

    static func canonicalName(_ name: String) -> String {
        name.replacingOccurrences(of: "’", with: "'")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func canonicalEntryName(_ deckLimitID: String) -> String {
        // "decklimit_<type>_<canonical-name>"; fall back to the whole id.
        let parts = deckLimitID.split(separator: "_", maxSplits: 2)
        return parts.count == 3 ? String(parts[2]) : deckLimitID
    }
}
