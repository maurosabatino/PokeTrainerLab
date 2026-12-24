import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Hand-tracked local tournaments with personal standings. Entry point
/// from Decks (next to Limitless tournaments) and from Competition.
struct PersonalTournamentsView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: PersonalTournamentsViewModel
    @State private var isNewPresented = false
    @State private var newName = ""

    init(repository: PersonalTournamentRepository, logger: AppLogger? = nil) {
        _viewModel = State(initialValue: PersonalTournamentsViewModel(repository: repository, logger: logger))
    }

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(appTheme.palette.warning)
                }
            }
            if viewModel.tournaments.isEmpty, !viewModel.isLoading {
                Section {
                    PTLStateView(PTLStateContent(
                        kind: .empty,
                        title: L10n.PersonalTournaments.title,
                        message: L10n.PersonalTournaments.empty,
                        systemImage: "list.number"
                    ))
                }
            }
            ForEach(viewModel.tournaments) { tournament in
                NavigationLink {
                    PersonalTournamentDetailView(viewModel: viewModel, tournamentID: tournament.id)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tournament.name).font(.headline)
                        Text(tournament.date, format: .dateTime.day().month().year())
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
            }
            .onDelete { offsets in
                let ids = offsets.map { viewModel.tournaments[$0].id }
                Task { for id in ids { await viewModel.deleteTournament(id: id) } }
            }
        }
        .navigationTitle(L10n.PersonalTournaments.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isNewPresented = true
                } label: {
                    Label(L10n.PersonalTournaments.new, systemImage: "plus")
                }
            }
        }
        .alert(L10n.PersonalTournaments.new, isPresented: $isNewPresented) {
            TextField(L10n.PersonalTournaments.namePlaceholder, text: $newName)
            Button(L10n.Common.cancel, role: .cancel) { newName = "" }
            Button(L10n.PersonalTournaments.new) {
                let name = newName
                newName = ""
                Task { await viewModel.createTournament(name: name) }
            }
        }
        .task { await viewModel.load() }
    }
}

private struct PersonalTournamentDetailView: View {
    @Environment(\.appTheme) private var appTheme
    let viewModel: PersonalTournamentsViewModel
    let tournamentID: UUID

    @State private var newPlayerName = ""
    @State private var playerAID: UUID?
    @State private var playerBID: UUID?
    @State private var outcome: PersonalMatchOutcome = .playerAWins
    @State private var startsNewRound = false
    @State private var pairingError: String?

    private var tournament: PersonalTournament? {
        viewModel.tournament(id: tournamentID)
    }

    var body: some View {
        List {
            if let tournament {
                standingsSection(tournament)
                playersSection(tournament)
                resultSection(tournament)
                roundsSection(tournament)
            }
        }
        .navigationTitle(tournament?.name ?? L10n.PersonalTournaments.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func standingsSection(_ tournament: PersonalTournament) -> some View {
        Section {
            ForEach(Array(viewModel.standings(for: tournament).enumerated()), id: \.element.id) { index, row in
                HStack {
                    Text(verbatim: "\(index + 1).")
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .frame(width: 32, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.player.name).font(.subheadline.weight(.medium))
                        Text(L10n.PersonalTournaments.record(wins: row.wins, draws: row.draws, losses: row.losses))
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    Spacer()
                    Text(L10n.PersonalTournaments.points(row.points))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
        } header: {
            Text(L10n.PersonalTournaments.standings)
        } footer: {
            Text(L10n.PersonalTournaments.tiebreakers)
        }
    }

    private func playersSection(_ tournament: PersonalTournament) -> some View {
        Section(L10n.PersonalTournaments.players) {
            ForEach(tournament.players) { player in
                Text(player.name)
            }
            HStack {
                TextField(L10n.PersonalTournaments.playerPlaceholder, text: $newPlayerName)
                Button(L10n.PersonalTournaments.addPlayer) {
                    let name = newPlayerName
                    newPlayerName = ""
                    Task { await viewModel.addPlayer(name: name, to: tournamentID) }
                }
                .disabled(newPlayerName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    @ViewBuilder
    private func resultSection(_ tournament: PersonalTournament) -> some View {
        Section(L10n.PersonalTournaments.addResult) {
            if tournament.players.count < 2 {
                Text(L10n.PersonalTournaments.needPlayers)
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.textSecondary)
            } else {
                Picker(L10n.PersonalTournaments.playerA, selection: $playerAID) {
                    ForEach(tournament.players) { player in
                        Text(player.name).tag(Optional(player.id))
                    }
                }
                Picker(L10n.PersonalTournaments.playerB, selection: $playerBID) {
                    ForEach(tournament.players) { player in
                        Text(player.name).tag(Optional(player.id))
                    }
                }
                Picker(L10n.PersonalTournaments.outcome, selection: $outcome) {
                    Text(L10n.PersonalTournaments.aWins).tag(PersonalMatchOutcome.playerAWins)
                    Text(L10n.PersonalTournaments.bWins).tag(PersonalMatchOutcome.playerBWins)
                    Text(L10n.PersonalTournaments.draw).tag(PersonalMatchOutcome.draw)
                    Text(L10n.PersonalTournaments.bye).tag(PersonalMatchOutcome.bye)
                }
                Toggle(L10n.PersonalTournaments.round((tournament.rounds.map(\.number).max() ?? 0) + 1),
                       isOn: $startsNewRound)
                if let pairingError {
                    Label(pairingError, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.warning)
                }
                Button(L10n.PersonalTournaments.addResult) {
                    Task { await submitResult(tournament) }
                }
                .disabled(playerAID == nil || (outcome != .bye && playerBID == nil))
            }
        }
    }

    private func submitResult(_ tournament: PersonalTournament) async {
        guard let playerAID else { return }
        let accepted = await viewModel.addResult(
            tournamentID: tournament.id, playerAID: playerAID, playerBID: playerBID,
            outcome: outcome, newRound: startsNewRound
        )
        pairingError = accepted ? nil : L10n.PersonalTournaments.samePlayer
        if accepted { startsNewRound = false }
    }

    @ViewBuilder
    private func roundsSection(_ tournament: PersonalTournament) -> some View {
        if !tournament.rounds.isEmpty {
            Section(L10n.PersonalTournaments.rounds) {
                ForEach(tournament.rounds.sorted { $0.number < $1.number }) { round in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.PersonalTournaments.round(round.number))
                            .font(.subheadline.weight(.semibold))
                        ForEach(round.matches) { match in
                            Text(verbatim: matchText(match, in: tournament))
                                .font(.footnote)
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private func matchText(_ match: PersonalTournamentMatch, in tournament: PersonalTournament) -> String {
        let nameA = tournament.players.first { $0.id == match.playerAID }?.name ?? "?"
        guard let playerBID = match.playerBID else { return "\(nameA) — \(L10n.PersonalTournaments.bye)" }
        let nameB = tournament.players.first { $0.id == playerBID }?.name ?? "?"
        switch match.outcome {
        case .playerAWins: return "\(nameA) > \(nameB)"
        case .playerBWins: return "\(nameB) > \(nameA)"
        case .draw: return "\(nameA) = \(nameB)"
        case .bye: return "\(nameA) — \(L10n.PersonalTournaments.bye)"
        }
    }
}
