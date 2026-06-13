import Foundation

@MainActor
final class InitialSyncViewModel: ObservableObject {
    @Published private(set) var progress: InitialSyncProgress?
    @Published private(set) var failedSets: [String] = []
    @Published private(set) var error: String?
    @Published private(set) var isCompleted: Bool = false

    private let useCase: InitialSyncUseCase
    private let ownershipMigrationUseCase: OwnershipMigrationUseCase
    private let onCompleted: () -> Void

    init(
        useCase: InitialSyncUseCase,
        ownershipMigrationUseCase: OwnershipMigrationUseCase,
        onCompleted: @escaping () -> Void
    ) {
        self.useCase = useCase
        self.ownershipMigrationUseCase = ownershipMigrationUseCase
        self.onCompleted = onCompleted
    }

    func startSync() async {
        error = nil
        isCompleted = false
        failedSets = []

        do {
            let result = try await useCase.execute(
                language: CardLanguage(identifier: "it-IT"),
                onProgress: { [weak self] syncProgress in
                    guard let self else { return }
                    await MainActor.run { self.progress = syncProgress }
                }
            )
            try await ownershipMigrationUseCase.executeIfNeeded()
            failedSets = result.failedSets
            isCompleted = true
            if result.failedSets.count < result.totalSets {
                onCompleted()
            }
        } catch {
            print("[InitialSync] Fatal error: \(error)")
            self.error = "Sync fallito: \(error.localizedDescription)"
        }
    }

    func retry() async {
        await startSync()
    }
}
