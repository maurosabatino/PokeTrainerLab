import AppIntents
import Foundation
import PokeTrainerLabDomain

/// Siri / Shortcuts entry points. Both intents only record a typed
/// `PendingAppAction` in the App Group and open the app; RootView
/// consumes it and the user confirms the actual write. That keeps the
/// intents nil-safe (no repository access, no wrong-deck saves) and
/// testable through the pending-action store.
enum MatchOutcomeIntentValue: String, AppEnum {
    case win
    case loss
    case tie

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Outcome")
    static let caseDisplayRepresentations: [MatchOutcomeIntentValue: DisplayRepresentation] = [
        .win: "Win",
        .loss: "Loss",
        .tie: "Tie"
    ]

    var matchOutcome: MatchOutcome {
        switch self {
        case .win: .win
        case .loss: .loss
        case .tie: .tie
        }
    }
}

struct RecordMatchIntent: AppIntent {
    static let title: LocalizedStringResource = "intents.record_match.title"
    static let openAppWhenRun = true

    @Parameter(title: "Opponent archetype")
    var opponentArchetype: String

    @Parameter(title: "Outcome", default: .win)
    var outcome: MatchOutcomeIntentValue

    @Parameter(title: "Deck name")
    var deckName: String?

    func perform() async throws -> some IntentResult {
        PendingAppActionStore().save(PendingAppAction(
            kind: .recordMatch,
            deckName: deckName,
            opponentArchetype: opponentArchetype,
            outcome: outcome.rawValue,
            createdAt: Date()
        ))
        return .result()
    }
}

struct OpenDeckIntent: AppIntent {
    static let title: LocalizedStringResource = "intents.open_deck.title"
    static let openAppWhenRun = true

    @Parameter(title: "Deck name")
    var deckName: String

    func perform() async throws -> some IntentResult {
        PendingAppActionStore().save(PendingAppAction(
            kind: .openDeck,
            deckName: deckName,
            opponentArchetype: nil,
            outcome: nil,
            createdAt: Date()
        ))
        return .result()
    }
}

struct PokeTrainerLabShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecordMatchIntent(),
            phrases: [
                "Registra partita in \(.applicationName)",
                "Record match in \(.applicationName)"
            ],
            shortTitle: "intents.record_match.title",
            systemImageName: "chart.bar"
        )
        AppShortcut(
            intent: OpenDeckIntent(),
            phrases: [
                "Apri mazzo in \(.applicationName)",
                "Open deck in \(.applicationName)"
            ],
            shortTitle: "intents.open_deck.title",
            systemImageName: "square.stack.3d.up"
        )
    }
}
