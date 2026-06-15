import Foundation
import Observation

@Observable
@MainActor
final class InitialSyncViewModel {
    private(set) var progress: InitialSyncProgress?
    private(set) var error: String?
    private(set) var isCompleted: Bool = false

    private let useCase: InitialSyncUseCase
    private let onCompleted: (SetMetadataCatalogDTO) -> Void
    private let logger: AppLogger?

    init(
        useCase: InitialSyncUseCase,
        onCompleted: @escaping (SetMetadataCatalogDTO) -> Void,
        logger: AppLogger? = nil
    ) {
        self.useCase = useCase
        self.onCompleted = onCompleted
        self.logger = logger
    }

    func startSync() async {
        error = nil
        isCompleted = false

        do {
            let catalog = try await useCase.executeMetadataSync { [weak self] syncProgress in
                guard let self else { return }
                await MainActor.run { self.progress = syncProgress }
            }
            isCompleted = true
            onCompleted(catalog)
        } catch {
            logger?.error("InitialSync fatal error: \(error)")
            self.error = "Sync fallito: \(error.localizedDescription)"
        }
    }

    func retry() async {
        await startSync()
    }
}
