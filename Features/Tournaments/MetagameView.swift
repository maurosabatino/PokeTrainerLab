import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct MetagameView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var model: MetagameViewModel
    private let deck: Deck?

    init(
        repository: TournamentRepository, deck: Deck? = nil, format: TournamentFormat = .standard,
        matchupRepository: MatchupMatrixRepository? = nil, logger: AppLogger? = nil
    ) {
        self.deck = deck
        let viewModel = MetagameViewModel(
            repository: repository, matchupRepository: matchupRepository, logger: logger, format: format
        )
        _model = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            Section {
                TournamentFormatPicker(selection: model.format) { format in
                    Task { await model.load(deckID: deck?.id, format: format) }
                }
            }
            if let error = model.errorMessage {
                Section {
                    PTLStateView(
                        PTLStateContent(
                            kind: .error,
                            title: L10n.Common.errorTitle,
                            message: error,
                            actionTitle: L10n.Common.retry
                        )
                    ) {
                        Task { await model.load(deckID: deck?.id) }
                    }
                }
            }
            if let snapshot = model.snapshot {
                sampleSection(snapshot)
                if let deck, snapshot.players > 0 { comparisonSection(snapshot, deck: deck) }
                if !snapshot.archetypes.isEmpty {
                    archetypeSection(snapshot)
                }
            } else if model.isLoading {
                PTLStateView(PTLStateContent(kind: .loading, title: L10n.Common.loading))
            }
        }
        .scrollContentBackground(.hidden)
        .background(appTheme.palette.background)
        .navigationTitle(L10n.Tournaments.meta)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if model.snapshot == nil { await model.load(deckID: deck?.id) }
        }
        .refreshable { await model.load(deckID: deck?.id) }
    }

    private func sampleSection(_ snapshot: MetagameSnapshot) -> some View {
        Section {
            if let dateRange = snapshot.dateRange {
                Text(dateRange.lowerBound..<dateRange.upperBound, format: .interval.day().month().year())
                Text(L10n.Tournaments.sampleCount(snapshot.eventCount, snapshot.requestedEvents))
                    .accessibilityIdentifier("metagame.sample")
                Text(L10n.Tournaments.players(snapshot.players))
            } else {
                Text(L10n.Tournaments.noStandings)
            }
        } header: {
            Text(L10n.Tournaments.source)
        } footer: {
            Text(L10n.Tournaments.sampleExplanation)
        }
    }

    private func archetypeSection(_ snapshot: MetagameSnapshot) -> some View {
        Section {
            ForEach(snapshot.archetypes) { archetype in
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    LabeledContent {
                        percentage(snapshot.share(players: archetype.players))
                    } label: {
                        Text(archetype.name).font(.headline)
                    }
                    if let rate = archetype.winRate {
                        LabeledContent(L10n.Tournaments.winRate) { percentage(rate) }
                            .font(.caption)
                    }
                }
                .accessibilityIdentifier("metagame.archetype")
            }
        } header: {
            Text(L10n.Tournaments.archetypes)
        } footer: {
            Text(L10n.Decks.Competition.rateExplanation)
        }
    }

    @ViewBuilder
    private func comparisonSection(_ snapshot: MetagameSnapshot, deck: Deck) -> some View {
        let counts = snapshot.comparison(entries: model.assessments)
        let assessed = counts.values.reduce(0, +)
        Section {
            Text(deck.name).font(.headline)
            if let error = model.matchupError {
                Text(error)
            } else {
                LabeledContent(L10n.Tournaments.assessed) {
                    percentage(snapshot.share(players: assessed))
                }
                .accessibilityIdentifier("metagame.assessed")
                ForEach(MatchupAssessment.allCases, id: \.self) { assessment in
                    if let players = counts[assessment] {
                        LabeledContent(L10n.Decks.Competition.assessment(assessment)) {
                            percentage(snapshot.share(players: players))
                        }
                    }
                }
                LabeledContent(L10n.Tournaments.unassessed) {
                    percentage(snapshot.share(players: snapshot.players - assessed))
                }
            }
        } header: {
            Text(L10n.Tournaments.comparison)
        } footer: {
            Text(L10n.Tournaments.comparisonExplanation)
        }
    }

    private func percentage(_ value: Double) -> some View {
        Text(value, format: .percent.precision(.fractionLength(0...1))).monospacedDigit()
    }
}
