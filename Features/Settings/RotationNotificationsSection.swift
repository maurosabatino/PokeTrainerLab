import Observation
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

@Observable
@MainActor
final class RotationNotificationsViewModel {
    private(set) var isOptedIn: Bool
    private(set) var rotatingCardCount: Int?
    private(set) var errorMessage: String?

    private let service: RotationNotificationService
    private let deckRepository: DeckRepository
    private let cardRepository: CardRepository
    private let userProfileRepository: any UserProfileRepository
    private let logger: AppLogger?

    init(
        service: RotationNotificationService = RotationNotificationService(),
        deckRepository: DeckRepository,
        cardRepository: CardRepository,
        userProfileRepository: any UserProfileRepository,
        logger: AppLogger? = nil
    ) {
        self.service = service
        self.deckRepository = deckRepository
        self.cardRepository = cardRepository
        self.userProfileRepository = userProfileRepository
        self.logger = logger
        isOptedIn = service.isOptedIn
    }

    func setOptedIn(_ enabled: Bool) async {
        isOptedIn = await service.setOptedIn(enabled)
        if isOptedIn {
            await refreshPlan()
        }
    }

    /// Re-evaluates rotating-soon cards across decks and re-plans (or
    /// cancels) the local reminder. Catalog cards are resolved per
    /// deck-limit identity, like Home, never by loading the whole catalog
    /// into the view layer.
    func refreshPlan() async {
        do {
            let language = userProfileRepository.load().cardLanguage
            let decks = try await deckRepository.decks()
            var affectedDecks = 0
            var rotatingCards = 0
            for deck in decks {
                var cardsByVariantID: [String: PokemonCard] = [:]
                var catalog: [PokemonCard] = []
                for deckLimitID in Set(deck.cards.map(\.deckLimitID)) {
                    let matches = try await cardRepository.cards(
                        matchingDeckLimitID: deckLimitID, language: language
                    )
                    catalog.append(contentsOf: matches)
                    for card in matches {
                        cardsByVariantID[card.id] = card
                    }
                }
                let report = DetectDeckRotationUseCase().execute(
                    deck: deck,
                    cardsByVariantID: cardsByVariantID,
                    format: .standard,
                    rotatingSoonMarks: DeckFormat.nextRotationMarks,
                    catalog: catalog
                )
                if report.rotatingSoonCount > 0 {
                    affectedDecks += 1
                    rotatingCards += report.rotatingSoonCount
                }
            }
            rotatingCardCount = rotatingCards
            errorMessage = nil
            await service.refresh(
                rotatingCardCount: rotatingCards,
                affectedDeckCount: affectedDecks
            )
        } catch {
            logger?.warning("Rotation notification evaluation failed: \(error)")
            errorMessage = L10n.Settings.Notifications.evaluationError
        }
    }
}

struct RotationNotificationsSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: RotationNotificationsViewModel

    init(
        deckRepository: DeckRepository,
        cardRepository: CardRepository,
        userProfileRepository: any UserProfileRepository,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: RotationNotificationsViewModel(
                deckRepository: deckRepository,
                cardRepository: cardRepository,
                userProfileRepository: userProfileRepository,
                logger: logger
            )
        )
    }

    var body: some View {
        Section {
            Toggle(
                L10n.Settings.Notifications.rotationToggle,
                isOn: Binding(
                    get: { viewModel.isOptedIn },
                    set: { enabled in
                        Task { [weak viewModel = viewModel] in
                            await viewModel?.setOptedIn(enabled)
                        }
                    }
                )
            )
            .accessibilityIdentifier("settings.rotationNotifications")
            if let count = viewModel.rotatingCardCount, viewModel.isOptedIn {
                Text(L10n.Settings.Notifications.rotationStatus(count))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if let errorMessage = viewModel.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.warning)
            }
        } header: {
            Text(L10n.Settings.Notifications.sectionTitle)
        } footer: {
            Text(L10n.Settings.Notifications.rotationFooter)
        }
        .task {
            if viewModel.isOptedIn {
                await viewModel.refreshPlan()
            }
        }
    }
}
