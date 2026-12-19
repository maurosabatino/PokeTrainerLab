import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class UserProfileViewModel {
    private(set) var profile: UserProfile
    private(set) var isChangingLanguage = false
    private(set) var lastSyncResult: CardSyncSummary?
    private(set) var syncWarning: String?
    private(set) var error: String?
    private(set) var downloadedLanguages: Set<CardLanguage> = []

    let availableCardLanguages: [CardLanguage] = [
        CardLanguage(identifier: "it-IT"),
        CardLanguage(identifier: "en-US"),
        CardLanguage(identifier: "de-DE"),
        CardLanguage(identifier: "fr-FR"),
        CardLanguage(identifier: "es-ES"),
        CardLanguage(identifier: "pt-BR"),
        .japanese
    ]

    private let userProfileRepository: any UserProfileRepository
    private let syncOrchestrator: any CardSyncService
    private let cardRepository: CardRepository

    init(
        userProfileRepository: any UserProfileRepository,
        syncOrchestrator: any CardSyncService,
        cardRepository: CardRepository
    ) {
        self.userProfileRepository = userProfileRepository
        self.syncOrchestrator = syncOrchestrator
        self.cardRepository = cardRepository
        profile = userProfileRepository.load()
    }

    /// Discovers which languages are already present in the local database by
    /// inspecting the `language` column on `pokemon_card` rows.
    func loadDownloadedLanguages() async {
        do {
            // Distinct-language query: no card rows are loaded at all.
            downloadedLanguages = Set(try await cardRepository.catalogLanguages())
        } catch {
            // Best-effort — failure here is non-fatal for UI.
        }
    }

    /// Triggers a per-language catalog sync. When the user picks a language
    /// that's not yet downloaded, this fans out series/sets/cards for that
    /// language only — existing languages are left untouched.
    func selectCardLanguage(_ language: CardLanguage) async {
        guard !isChangingLanguage else { return }
        isChangingLanguage = true
        error = nil
        syncWarning = nil

        if downloadedLanguages.contains(language) {
            // Already on disk; just flip the user profile.
            var updated = profile
            updated.cardLanguage = language
            userProfileRepository.save(updated)
            profile = updated
            isChangingLanguage = false
            return
        }

        // Metadata only for the new language — cards download on-demand when
        // the user opens an expansion. Same approach as InitialSync.
        let result = await syncOrchestrator.syncMetadata(languages: [language])
        lastSyncResult = result
        if result.isPartial {
            let partial = result.partialCoverage.first
            syncWarning = L10n.Settings.Profile.partialSync(
                obtained: partial?.obtainedCount ?? 0,
                expected: partial?.expectedCount ?? 0
            )
        }
        if !result.isComplete {
            // Required metadata is below the completeness threshold: keep the
            // previous language instead of checkpointing a partial catalog.
            error = syncWarning ?? L10n.Settings.Profile.downloadError(
                result.failures.first?.message ?? ""
            )
        } else {
            var updated = profile
            updated.cardLanguage = language
            userProfileRepository.save(updated)
            profile = updated
            downloadedLanguages.insert(language)
        }
        isChangingLanguage = false
    }

    func updateDisplayName(_ name: String) {
        var updated = profile
        updated.displayName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        userProfileRepository.save(updated)
        profile = updated
    }

    /// Saves the Play! identity (name, Player ID, date of birth, age
    /// division) edited in Settings or in the deck list export sheet.
    func updatePlayIdentity(_ draft: PlayIdentityDraft) {
        let updated = draft.applied(to: profile)
        guard updated != profile else { return }
        userProfileRepository.save(updated)
        profile = updated
    }

    func selectCompetitiveFormat(_ format: DeckFormat) {
        var updated = profile
        updated.competitiveFormat = format
        userProfileRepository.save(updated)
        profile = updated
    }
}
