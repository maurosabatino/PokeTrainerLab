import PokeTrainerLabDomain
import SwiftUI

struct HomeCompetitionOverview: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.tournamentWorkspace) private var tournaments
    @Environment(\.competitionRepository) private var repository
    let deck: Deck?
    let format: DeckFormat
    let logger: AppLogger?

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
                            overviewRow(title: L10n.Home.deckStatistics, subtitle: deck.name, icon: "chart.bar") {
                                Image(systemName: "chevron.right").foregroundStyle(PTLColors.secondaryText)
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
                                Image(systemName: "chevron.right").foregroundStyle(PTLColors.secondaryText)
                            }
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                    if let tournaments {
                        NavigationLink {
                            MetagameView(repository: tournaments.repository, deck: deck, matchupRepository: repository, logger: logger)
                        } label: {
                            overviewRow(title: L10n.Home.metaSnapshot, subtitle: L10n.Tournaments.source, icon: "trophy") {
                                Image(systemName: "chevron.right").foregroundStyle(PTLColors.secondaryText)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("metagame.home")
                    }
                }
            }
        }
    }

    private func overviewRow<Trailing: View>(
        title: String, subtitle: String, icon: String, @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: PTLSpacing.md) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(PTLColors.secondaryText)
                .frame(width: 48, height: 56)
                .background(theme.palette.tint, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(PTLColors.secondaryText)
            }
            Spacer(minLength: 0)
            trailing()
        }
        .accessibilityElement(children: .combine)
    }
}
