import Foundation
import GRDB

struct ChangeLanguageUseCase {
    let database: AppDatabase
    let initialSyncUseCase: InitialSyncUseCase
    let userProfileRepository: any UserProfileRepository

    func downloadedLanguages() async throws -> Set<CardLanguage> {
        try await database.dbWriter.read { db in
            let identifiers = try String.fetchAll(db, sql: "SELECT DISTINCT language FROM pokemonCard")
            return Set(identifiers.map { CardLanguage(identifier: $0) })
        }
    }

    func execute(
        newLanguage: CardLanguage,
        onProgress: (@Sendable (InitialSyncProgress) -> Void)?
    ) async throws {
        let downloaded = try await downloadedLanguages()
        if downloaded.contains(newLanguage) {
            var profile = userProfileRepository.load()
            profile.cardLanguage = newLanguage
            userProfileRepository.save(profile)
            return
        }

        _ = try await initialSyncUseCase.execute(language: newLanguage) { progress in
            onProgress?(progress)
        }

        var profile = userProfileRepository.load()
        profile.cardLanguage = newLanguage
        userProfileRepository.save(profile)
    }
}
