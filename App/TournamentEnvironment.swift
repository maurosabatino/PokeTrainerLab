import PokeTrainerLabDomain
import SwiftUI

struct TournamentWorkspace {
    let repository: TournamentRepository
    let cardRepository: CardRepository
    let deckRepository: DeckRepository
    let userProfileRepository: any UserProfileRepository
    let logger: AppLogger
    let onDeckImported: (Deck) -> Void
}

private struct TournamentWorkspaceKey: EnvironmentKey {
    static let defaultValue: TournamentWorkspace? = nil
}

extension EnvironmentValues {
    var tournamentWorkspace: TournamentWorkspace? {
        get { self[TournamentWorkspaceKey.self] }
        set { self[TournamentWorkspaceKey.self] = newValue }
    }
}
