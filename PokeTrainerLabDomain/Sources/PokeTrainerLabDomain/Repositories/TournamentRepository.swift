public protocol TournamentRepository: Sendable {
    func tournaments(page: Int) async throws -> TournamentPage
    func standings(tournamentID: Tournament.ID) async throws -> [TournamentStanding]
}
