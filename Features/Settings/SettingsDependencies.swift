import Foundation
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

/// Typed dependencies for Settings, built by the composition root
/// (`RootView`). Settings no longer knows the composition-root container:
/// this is the boundary a future Settings module extraction needs —
/// every field is a Domain protocol or a design-system/app value type,
/// never a concrete data-layer object. See
/// Docs/architecture/modularization.md.
struct SettingsDependencies {
    let deckRepository: DeckRepository
    let cardRepository: CardRepository
    let cardOwnershipRepository: CardOwnershipRepository
    let userProfileRepository: any UserProfileRepository
    let appearance: AppAppearance
    let collectionImportRepository: any CollectionImportRepository
    let fileLoader: any CollectionImportFileLoading
    let cardSyncService: any CardSyncService
    let logger: AppLogger
    let userDataSyncEngine: any UserDataSyncEngine
    let banListRepository: any BanListRepository
    let aiCoachingWorkspace: AICoachingWorkspace
    let cardTraderWorkspace: CardTraderWorkspace
    let syncStateRepository: SyncStateRepository
    let imageCache: ImageDiskCache?
    let deckNoteRepository: DeckNoteRepository?
    let competitionBackupRepository: CompetitionBackupRepository?
}
