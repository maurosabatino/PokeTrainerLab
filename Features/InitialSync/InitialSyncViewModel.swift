import Foundation
import Observation

@Observable
@MainActor
final class InitialSyncViewModel {
    private(set) var progress: InitialSyncProgress?
    private(set) var failedSets: [String] = []
    private(set) var skippedCards: Int = 0
    private(set) var error: String?
    private(set) var isCompleted: Bool = false

    private let useCase: InitialSyncUseCase
    private let ownershipMigrationUseCase: OwnershipMigrationUseCase
    private let userProfileRepository: any UserProfileRepository
    private let onCompleted: () -> Void
    private let logger: AppLogger?

    init(
        useCase: InitialSyncUseCase,
        ownershipMigrationUseCase: OwnershipMigrationUseCase,
        userProfileRepository: any UserProfileRepository = UserDefaultsUserProfileRepository(),
        onCompleted: @escaping () -> Void,
        logger: AppLogger? = nil
    ) {
        self.useCase = useCase
        self.ownershipMigrationUseCase = ownershipMigrationUseCase
        self.userProfileRepository = userProfileRepository
        self.onCompleted = onCompleted
        self.logger = logger
    }

    func startSync() async {
        error = nil
        isCompleted = false
        failedSets = []

        do {
            let result = try await useCase.execute(
                language: userProfileRepository.load().cardLanguage,
                onProgress: { [weak self] syncProgress in
                    guard let self else { return }
                    await MainActor.run { self.progress = syncProgress }
                }
            )
            try await ownershipMigrationUseCase.executeIfNeeded()
            failedSets = result.failedSets
            skippedCards = result.skippedCards
            isCompleted = true
            if result.failedSets.count < result.totalSets {
                onCompleted()
            }
        } catch {
            logger?.error("InitialSync fatal error: \(error)")
            self.error = "Sync fallito: \(error.localizedDescription)"
        }
    }

    func retry() async {
        await startSync()
    }
}
