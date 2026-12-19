import PokeTrainerLabDomain
import SwiftUI

struct DeckCompetitionLink: View {
    @Environment(\.competitionRepository) private var repository
    let deck: Deck
    let format: DeckFormat
    let logger: AppLogger?

    var body: some View {
        if let repository {
            Section {
                NavigationLink {
                    DeckCompetitionView(
                        deck: deck, format: format, matchRepository: repository, matchupRepository: repository,
                        variantRepository: repository as? DeckVariantRepository, logger: logger
                    )
                } label: {
                    Label(L10n.Decks.Competition.title, systemImage: "chart.bar.xaxis")
                }
                .accessibilityIdentifier("deck.competition")
            }
        }
    }
}
