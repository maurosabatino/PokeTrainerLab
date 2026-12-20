import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct HomeCompetitionOverview: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.tournamentWorkspace) private var tournaments
    @Environment(\.competitionRepository) private var repository
    let deck: Deck?
    let format: DeckFormat
    let logger: AppLogger?
    @State private var viewModel = HomeCompetitionOverviewViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.Home.competitiveOverview).font(.headline)
            PTLCardContainer {
                VStack(spacing: PTLSpacing.md) {
                    if let deck, let repository {
                        NavigationLink {
                            DeckCompetitionView(
                                deck: deck, format: format, matchRepository: repository, matchupRepository: repository,
                                variantRepository: repository as? DeckVariantRepository, logger: logger
                            )
                        } label: {
                            overviewRow(
                                title: L10n.Home.deckStatistics, subtitle: deckStatisticsSubtitle(deck: deck),
                                icon: "chart.bar"
                            ) {
                                Image(systemName: "chevron.right").foregroundStyle(theme.palette.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home.deckStatistics")
                        if tournaments != nil { Divider() }
                    }
                    if let tournaments, let repository {
                        NavigationLink {
                            PlayerHistoryView(repository: repository, deckRepository: tournaments.deckRepository, logger: logger)
                        } label: {
                            overviewRow(
                                title: L10n.Decks.Competition.playerHistory,
                                subtitle: L10n.Decks.Competition.history,
                                icon: "chart.xyaxis.line"
                            ) {
                                Image(systemName: "chevron.right").foregroundStyle(theme.palette.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                    if let tournaments {
                        NavigationLink {
                            MetagameView(repository: tournaments.repository, deck: deck, matchupRepository: repository, logger: logger)
                        } label: {
                            overviewRow(
                                title: L10n.Home.metaSnapshot, subtitle: metaSnapshotSubtitle, icon: "trophy"
                            ) {
                                Image(systemName: "chevron.right").foregroundStyle(theme.palette.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("metagame.home")
                    }
                }
            }
        }
        .task(id: deck?.id) { await viewModel.load(loadRequest) }
    }

    private var loadRequest: HomeCompetitionOverviewViewModel.LoadRequest {
        HomeCompetitionOverviewViewModel.LoadRequest(
            deckID: deck?.id,
            matchRepository: repository,
            tournamentRepository: tournaments?.repository,
            logger: logger
        )
    }

    private func deckStatisticsSubtitle(deck: Deck) -> String {
        guard let statistics = viewModel.deckStatistics, statistics.totalMatches > 0 else {
            return "\(deck.name) · \(L10n.Home.noRecordedMatches)"
        }
        let percentage = statistics.winRate.formatted(.percent.precision(.fractionLength(0)))
        return "\(deck.name) · \(L10n.Decks.Competition.record(statistics)) · \(percentage)"
    }

    private var metaSnapshotSubtitle: String {
        guard let top = viewModel.metaTopArchetype, let share = viewModel.metaTopShare,
              let eventName = viewModel.metaEventName else {
            return L10n.Tournaments.source
        }
        let percentage = share.formatted(.percent.precision(.fractionLength(0)))
        return L10n.Home.metaTop(archetype: top.name, share: percentage, event: eventName)
    }

    private func overviewRow<Trailing: View>(
        title: String, subtitle: String, icon: String, @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: PTLSpacing.md) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(theme.palette.textSecondary)
                .frame(width: 48, height: 56)
                .background(theme.palette.tint, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(theme.palette.textSecondary)
            }
            Spacer(minLength: 0)
            trailing()
        }
        .accessibilityElement(children: .combine)
    }
}
