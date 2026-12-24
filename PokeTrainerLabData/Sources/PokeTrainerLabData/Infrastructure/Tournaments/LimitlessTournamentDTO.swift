import Foundation
import PokeTrainerLabDomain

struct LimitlessEventDTO: Decodable {
    let id: String
    let game: String
    let format: String
    let name: String
    let date: Date
    let players: Int

    var event: Tournament? {
        guard let format = TournamentFormat(apiID: format) else { return nil }
        return Tournament(id: id, name: name, date: date, players: players, format: format)
    }
}

struct LimitlessStandingDTO: Decodable {
    struct Archetype: Decodable {
        let id: String
        let name: String
    }

    struct Decklist: Decodable {
        struct Card: Decodable {
            let count: Int
            let set: String
            let number: String
            let name: String

            func line(section: DeckSection) -> DeckImportLine? {
                guard (1...60).contains(count), !set.isEmpty, !number.isEmpty, !name.isEmpty else { return nil }
                return DeckImportLine(quantity: count, name: name, setCode: set, collectorNumber: number, section: section)
            }
        }

        let pokemon: [Card]?
        let trainer: [Card]?
        let energy: [Card]?

        var lines: [DeckImportLine] {
            let groups: [(DeckSection, [Card]?)] = [(.pokemon, pokemon), (.trainer, trainer), (.energy, energy)]
            return groups.flatMap { section, cards in (cards ?? []).compactMap { $0.line(section: section) } }
        }
    }

    let player: String
    let name: String
    let placing: Int?
    let record: MatchStatistics?
    let deck: Archetype?
    let decklist: Decklist?

    var standing: TournamentStanding {
        let rank = placing.flatMap { $0 > 0 ? $0 : nil }
        return TournamentStanding(
            id: player, playerName: name, placing: rank, archetypeID: deck?.id, archetypeName: deck?.name,
            record: record, decklist: decklist?.lines ?? []
        )
    }
}
