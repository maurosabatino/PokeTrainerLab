import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class PersonalTournamentsViewModel {
    private(set) var tournaments: [PersonalTournament] = []
    private(set) var errorMessage: String?
    private(set) var isLoading = false

    private let repository: PersonalTournamentRepository
    private let standingsUseCase = ComputePersonalStandingsUseCase()
    private let logger: AppLogger?

    init(repository: PersonalTournamentRepository, logger: AppLogger? = nil) {
        self.repository = repository
        self.logger = logger
    }

    func standings(for tournament: PersonalTournament) -> [PersonalStanding] {
        standingsUseCase.execute(tournament: tournament)
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            tournaments = try await repository.personalTournaments()
            errorMessage = nil
        } catch {
            logger?.error("Failed loading personal tournaments: \(error)")
            errorMessage = L10n.PersonalTournaments.loadError
        }
    }

    func createTournament(name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        await persist(PersonalTournament(name: trimmed))
    }

    func deleteTournament(id: UUID) async {
        do {
            try await repository.deletePersonalTournament(id: id)
            tournaments.removeAll { $0.id == id }
        } catch {
            logger?.error("Failed deleting personal tournament: \(error)")
            errorMessage = L10n.PersonalTournaments.saveError
        }
    }

    func addPlayer(name: String, to tournamentID: UUID) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var tournament = tournament(id: tournamentID) else { return }
        tournament.players.append(PersonalTournamentPlayer(name: trimmed))
        await persist(tournament)
    }

    /// Appends a result to the current (last) round, opening round 1 when
    /// the tournament has none yet. Returns false on an invalid pairing
    /// so the view can explain instead of silently dropping it.
    func addResult(
        tournamentID: UUID, playerAID: UUID, playerBID: UUID?,
        outcome: PersonalMatchOutcome, newRound: Bool
    ) async -> Bool {
        guard var tournament = tournament(id: tournamentID),
              tournament.players.contains(where: { $0.id == playerAID }) else { return false }
        if outcome != .bye {
            guard let playerBID, playerBID != playerAID,
                  tournament.players.contains(where: { $0.id == playerBID }) else { return false }
        }
        let match = PersonalTournamentMatch(
            playerAID: playerAID,
            playerBID: outcome == .bye ? nil : playerBID,
            outcome: outcome
        )
        if newRound || tournament.rounds.isEmpty {
            let number = (tournament.rounds.map(\.number).max() ?? 0) + 1
            tournament.rounds.append(PersonalTournamentRound(number: number, matches: [match]))
        } else {
            tournament.rounds[tournament.rounds.count - 1].matches.append(match)
        }
        await persist(tournament)
        return errorMessage == nil
    }

    func tournament(id: UUID) -> PersonalTournament? {
        tournaments.first { $0.id == id }
    }

    private func persist(_ tournament: PersonalTournament) async {
        do {
            try await repository.save(tournament)
            tournaments.removeAll { $0.id == tournament.id }
            tournaments.append(tournament)
            tournaments.sort { $0.date > $1.date }
            errorMessage = nil
        } catch {
            logger?.error("Failed saving personal tournament: \(error)")
            errorMessage = L10n.PersonalTournaments.saveError
        }
    }
}
