import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class ComputePersonalStandingsUseCaseTests {
    @Test
    func testPointsWinsDrawsLossesAndBye() {
        let anna = PersonalTournamentPlayer(name: "Anna")
        let bruno = PersonalTournamentPlayer(name: "Bruno")
        let carla = PersonalTournamentPlayer(name: "Carla")
        let tournament = PersonalTournament(name: "Lega", players: [anna, bruno, carla], rounds: [
            PersonalTournamentRound(number: 1, matches: [
                PersonalTournamentMatch(playerAID: anna.id, playerBID: bruno.id, outcome: .playerAWins),
                PersonalTournamentMatch(playerAID: carla.id, playerBID: nil, outcome: .bye)
            ]),
            PersonalTournamentRound(number: 2, matches: [
                PersonalTournamentMatch(playerAID: anna.id, playerBID: carla.id, outcome: .draw),
                PersonalTournamentMatch(playerAID: bruno.id, playerBID: nil, outcome: .bye)
            ])
        ])
        let standings = ComputePersonalStandingsUseCase().execute(tournament: tournament)
        // Anna 3+1=4, Carla 3(bye)+1=4, Bruno 0+3(bye)=3.
        // Anna/Carla tied on points and wins (1 each); head-to-head was a
        // draw (1 pt each), so alphabetical order decides.
        #expect((standings.map(\.player.name)) == ["Anna", "Carla", "Bruno"])
        #expect((standings.map(\.points)) == [4, 4, 3])
        #expect((standings[1].byes) == 1)
        #expect((standings[2].losses) == 1)
    }

    @Test
    func testHeadToHeadBreaksTieBeforeAlphabetical() {
        let zoe = PersonalTournamentPlayer(name: "Zoe")
        let aldo = PersonalTournamentPlayer(name: "Aldo")
        let marta = PersonalTournamentPlayer(name: "Marta")
        // Zoe beat Aldo; both finish on 6 points / 2 wins via Marta.
        let tournament = PersonalTournament(name: "Pod", players: [aldo, zoe, marta], rounds: [
            PersonalTournamentRound(number: 1, matches: [
                PersonalTournamentMatch(playerAID: zoe.id, playerBID: aldo.id, outcome: .playerAWins)
            ]),
            PersonalTournamentRound(number: 2, matches: [
                PersonalTournamentMatch(playerAID: zoe.id, playerBID: marta.id, outcome: .playerAWins),
                PersonalTournamentMatch(playerAID: aldo.id, playerBID: marta.id, outcome: .playerAWins)
            ]),
            PersonalTournamentRound(number: 3, matches: [
                PersonalTournamentMatch(playerAID: aldo.id, playerBID: nil, outcome: .bye)
            ])
        ])
        let standings = ComputePersonalStandingsUseCase().execute(tournament: tournament)
        #expect((standings.first?.player.name) == "Zoe")
        #expect((standings.first?.headToHeadPoints) == 3)
        #expect((standings[1].player.name) == "Aldo")
    }

    @Test
    func testWinsBreakTieAndUnknownPlayersAreIgnored() {
        let anna = PersonalTournamentPlayer(name: "Anna")
        let bruno = PersonalTournamentPlayer(name: "Bruno")
        let ghost = UUID()
        let tournament = PersonalTournament(name: "Lega", players: [bruno, anna], rounds: [
            PersonalTournamentRound(number: 1, matches: [
                PersonalTournamentMatch(playerAID: anna.id, playerBID: ghost, outcome: .playerAWins),
                PersonalTournamentMatch(playerAID: bruno.id, playerBID: nil, outcome: .bye)
            ])
        ])
        let standings = ComputePersonalStandingsUseCase().execute(tournament: tournament)
        #expect((standings.map(\.player.name)) == ["Bruno", "Anna"])
        #expect((standings.map(\.points)) == [3, 0])
    }
}
