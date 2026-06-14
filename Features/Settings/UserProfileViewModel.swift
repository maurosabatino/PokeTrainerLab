import Foundation
import Observation

@Observable
@MainActor
final class UserProfileViewModel {
    private(set) var profile: UserProfile
    private(set) var isChangingLanguage = false
    private(set) var languageChangeProgress: InitialSyncProgress?
    private(set) var error: String?
    private(set) var downloadedLanguages: Set<CardLanguage> = []

    let availableCardLanguages: [CardLanguage] = [
        CardLanguage(identifier: "it-IT"),
        CardLanguage(identifier: "en-US"),
        CardLanguage(identifier: "de-DE"),
        CardLanguage(identifier: "fr-FR"),
        CardLanguage(identifier: "es-ES"),
        CardLanguage(identifier: "pt-BR")
    ]

    private let userProfileRepository: any UserProfileRepository
    private let changeLanguageUseCase: ChangeLanguageUseCase

    init(
        userProfileRepository: any UserProfileRepository,
        changeLanguageUseCase: ChangeLanguageUseCase
    ) {
        self.userProfileRepository = userProfileRepository
        self.changeLanguageUseCase = changeLanguageUseCase
        profile = userProfileRepository.load()
    }

    func loadDownloadedLanguages() async {
        do {
            downloadedLanguages = try await changeLanguageUseCase.downloadedLanguages()
        } catch {}
    }

    func selectCardLanguage(_ language: CardLanguage) async {
        guard !isChangingLanguage else { return }
        isChangingLanguage = true
        languageChangeProgress = nil
        error = nil

        do {
            try await changeLanguageUseCase.execute(newLanguage: language) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.languageChangeProgress = progress
                }
            }
            profile = userProfileRepository.load()
            downloadedLanguages.insert(language)
        } catch {
            self.error = L10n.Settings.Profile.downloadError(error.localizedDescription)
        }

        isChangingLanguage = false
        languageChangeProgress = nil
    }

    func selectCompetitiveFormat(_ format: DeckFormat) {
        var updated = profile
        updated.competitiveFormat = format
        userProfileRepository.save(updated)
        profile = updated
    }
}
