import Foundation

public struct MatchLogTurn: Sendable, Equatable {
    public let number: Int
    public let player: String
    public let actions: [String]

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

public struct ParsedMatchLog: Sendable, Equatable {
    public let setup: [String]
    public let turns: [MatchLogTurn]
}

/// Groups the English Battle Log export by its player-turn headers.
/// Unrecognized actions remain visible verbatim.
public struct ParseMatchLogUseCase: Sendable {
    public init() {}

    public func execute(_ text: String) -> ParsedMatchLog {
        var setup: [String] = []
        var turns: [MatchLogTurn] = []
        var current: (number: Int, player: String)?
        var actions: [String] = []

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if let header = turnHeader(line) {
                if let current {
                    turns.append(MatchLogTurn(number: current.number, player: current.player, actions: actions))
                }
                current = header
                actions = []
            } else if current != nil {
                actions.append(line)
            } else if line != "Setup" {
                setup.append(line)
            }
        }
        if let current {
            turns.append(MatchLogTurn(number: current.number, player: current.player, actions: actions))
        }
        return ParsedMatchLog(setup: setup, turns: turns)
    }

    private func turnHeader(_ line: String) -> (number: Int, player: String)? {
        let playerAndNumber: (player: Substring, number: Substring)
        let classicPrefix = "Turn #"
        if line.hasPrefix(classicPrefix), let separator = line.range(of: " - ") {
            let owner = line[separator.upperBound...]
            if owner.hasSuffix("'s Turn") || owner.hasSuffix("’s Turn") {
                playerAndNumber = (owner.dropLast("'s Turn".count), line[..<separator.lowerBound].dropFirst(classicPrefix.count))
            } else {
                return nil
            }
        } else if line.hasSuffix(")"), let separator = line.range(of: " (Turn ", options: .backwards) {
            let owner = line[..<separator.lowerBound]
            guard owner.hasSuffix("'s Turn") || owner.hasSuffix("’s Turn") else { return nil }
            playerAndNumber = (owner.dropLast("'s Turn".count), line[separator.upperBound...].dropLast())
        } else {
            return nil
        }
        let player = playerAndNumber.player.trimmingCharacters(in: .whitespaces)
        let numberText = playerAndNumber.number.trimmingCharacters(in: .whitespaces)
        guard !player.isEmpty, let number = Int(numberText), number > 0 else { return nil }
        return (number, player)
    }
}
