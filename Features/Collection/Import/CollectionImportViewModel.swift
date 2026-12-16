import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class CollectionImportViewModel {
    var language: CardLanguage
    private(set) var filename: String?
    private(set) var plan: CollectionImportPlan?
    private(set) var isWorking = false
    private(set) var didImport = false
    private(set) var errorMessage: String?
    private let repository: CollectionImportRepository
    private let fileLoader: any CollectionImportFileLoading
    private let logger: AppLogger?

    init(
        repository: CollectionImportRepository,
        fileLoader: any CollectionImportFileLoading,
        language: CardLanguage,
        logger: AppLogger? = nil
    ) {
        self.repository = repository
        self.fileLoader = fileLoader
        self.language = language
        self.logger = logger
    }

    func prepare(url: URL) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        plan = nil
        didImport = false
        errorMessage = nil
        filename = url.lastPathComponent
        do {
            let loader = fileLoader
            let parsed = try await Task.detached(priority: .userInitiated) {
                try loader.load(url)
            }.value
            try Task.checkCancellation()
            plan = try await repository.prepare(parsed, internationalLanguage: language)
        } catch is CancellationError {
            return
        } catch {
            logger?.error("CSV import preview failed: \(error)")
            errorMessage = L10n.CollectionImport.readError
        }
    }

    func importCollection() async {
        guard let plan, !plan.ownerships.isEmpty, !isWorking, !didImport else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await repository.apply(plan)
            errorMessage = nil
            didImport = true
        } catch {
            logger?.error("CSV collection import failed: \(error)")
            errorMessage = L10n.CollectionImport.saveError
        }
    }

    func fileSelectionFailed(_ error: Error) {
        logger?.error("CSV file selection failed: \(error)")
        errorMessage = L10n.CollectionImport.readError
    }
}
