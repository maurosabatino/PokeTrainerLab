import Charts
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct PlayerHistoryView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var model: PlayerHistoryViewModel

    init(repository: MatchRecordRepository, deckRepository: DeckRepository, logger: AppLogger?) {
        _model = State(initialValue: PlayerHistoryViewModel(repository: repository, deckRepository: deckRepository, logger: logger))
    }

    var body: some View {
        List {
            if model.isLoading {
                PTLStateView(PTLStateContent(kind: .loading, title: L10n.Common.loading))
            } else if let error = model.errorMessage {
                PTLStateView(
                    PTLStateContent(
                        kind: .error,
                        title: L10n.Common.errorTitle,
                        message: error,
                        actionTitle: L10n.Common.retry
                    )
                ) {
                    Task { await model.load() }
                }
            } else if model.overall.totalMatches == 0 {
                PTLStateView(
                    PTLStateContent(kind: .empty, title: L10n.Decks.Competition.emptyMatches, systemImage: "chart.bar")
                )
            } else {
                Section {
                    DeckMatchStatisticsRow(name: L10n.Decks.Competition.playerHistory, statistics: model.overall)
                    Chart {
                        ForEach(model.months) { month in
                            AreaMark(
                                x: .value(L10n.Decks.Competition.month, month.id),
                                y: .value(L10n.Tournaments.winRate, month.stats.winRate)
                            )
                            .foregroundStyle(appTheme.palette.accent.opacity(0.14))
                            .interpolationMethod(.catmullRom)
                            LineMark(
                                x: .value(L10n.Decks.Competition.month, month.id),
                                y: .value(L10n.Tournaments.winRate, month.stats.winRate)
                            )
                            .foregroundStyle(appTheme.palette.accent)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .interpolationMethod(.catmullRom)
                            PointMark(
                                x: .value(L10n.Decks.Competition.month, month.id),
                                y: .value(L10n.Tournaments.winRate, month.stats.winRate)
                            )
                            .foregroundStyle(appTheme.palette.accent)
                            .symbolSize(56)
                        }
                    }
                    .foregroundStyle(appTheme.palette.accent)
                    .chartYScale(domain: 0...1)
                    .chartYAxis {
                        AxisMarks(values: [0.0, 0.5, 1.0]) { value in
                            AxisGridLine()
                            AxisValueLabel {
                                if let rate = value.as(Double.self) { Text(rate, format: .percent) }
                            }
                        }
                    }
                    .frame(minHeight: 180)
                } footer: {
                    Text(L10n.Decks.Competition.rateExplanation)
                }
                if !model.byDeck.isEmpty {
                    Section(L10n.Common.Tab.decks) {
                        ForEach(model.byDeck, id: \.id) { group in
                            DeckMatchStatisticsRow(name: group.name, statistics: group.stats)
                        }
                    }
                }
                Section(L10n.Decks.Competition.format) {
                    ForEach(model.byFormat, id: \.format) { group in
                        DeckMatchStatisticsRow(name: group.format.displayName, statistics: group.stats)
                    }
                }
                if !model.byEvent.isEmpty {
                    Section(L10n.Decks.Competition.byEvent) {
                        ForEach(model.byEvent, id: \.name) { group in
                            DeckMatchStatisticsRow(name: group.name, statistics: group.stats)
                        }
                    }
                }
            }
        }
        .navigationTitle(L10n.Decks.Competition.playerHistory)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
    }
}
