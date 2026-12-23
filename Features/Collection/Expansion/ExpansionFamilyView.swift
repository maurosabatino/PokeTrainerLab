import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem
import SwiftUI

/// One expansion destination with independently numbered sections.
/// Reuse the ordinary expansion screen unchanged for each physical set,
/// including its sync, binder, progress, selection and ownership logic.
struct ExpansionFamilyView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var sections: [CardSet]
    @State private var selectedID: CardSet.ID
    private let initialSet: CardSet
    private let cardSetRepository: (any CardSetRepository)?
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let syncOrchestrator: (any CardSyncService)?
    private let preferencesStore: ExpansionViewPreferencesStore?
    private let logger: AppLogger?
    private let offlineDownloads: OfflineDownloadManager?

    init(
        set: CardSet,
        knownSections: [CardSet] = [],
        cardSetRepository: (any CardSetRepository)? = nil,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        syncOrchestrator: (any CardSyncService)? = nil,
        preferencesStore: ExpansionViewPreferencesStore? = nil,
        logger: AppLogger? = nil,
        offlineDownloads: OfflineDownloadManager? = nil
    ) {
        initialSet = set
        self.cardSetRepository = cardSetRepository
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.syncOrchestrator = syncOrchestrator
        self.preferencesStore = preferencesStore
        self.logger = logger
        self.offlineDownloads = offlineDownloads
        _sections = State(initialValue: ExpansionSectionFamily.sections(for: set, available: knownSections))
        _selectedID = State(initialValue: set.id)
    }

    private var selected: CardSet { sections.first { $0.id == selectedID } ?? initialSet }

    var body: some View {
        ExpansionView(
            set: selected, cardRepository: cardRepository, cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository, syncOrchestrator: syncOrchestrator,
            preferencesStore: preferencesStore, logger: logger, offlineDownloads: offlineDownloads,
            familyTitle: sections.count > 1 ? sections.first?.name : nil
        )
        .id(selected.id)
        .safeAreaInset(edge: .top, spacing: 0) {
            if sections.count > 1 {
                Picker(L10n.Collection.Catalog.expansionSection, selection: $selectedID) {
                    ForEach(sections) { section in
                        Text(ExpansionSectionFamily.isClassicSection(section)
                             ? L10n.Collection.Catalog.classicSection : L10n.Collection.Catalog.mainSection)
                            .tag(section.id)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, PTLSpacing.md)
                .padding(.vertical, PTLSpacing.xs)
                .background(appTheme.palette.background)
                .accessibilityIdentifier("expansion.family.sections")
            }
        }
        .task(id: initialSet.id) {
            // Search and My Collection may arrive with only one set.
            guard ExpansionSectionFamily.isMember(initialSet), sections.count == 1, let cardSetRepository else { return }
            do {
                let available = try await cardSetRepository.sets(language: initialSet.language)
                guard !Task.isCancelled else { return }
                sections = ExpansionSectionFamily.sections(for: initialSet, available: available)
            } catch {
                logger?.warning("Expansion sections unavailable: \(error)")
            }
        }
    }
}
