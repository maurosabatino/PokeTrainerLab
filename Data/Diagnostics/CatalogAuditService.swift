import Foundation
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

/// Transient, deduplicated probes. At most three active asset checks; stop
/// requesting a provider after forbidden/rate-limit responses during this run.
private actor CatalogArtworkProbe {
    private let session = PTLImageDownload.ephemeralSession()
    private var results: [URL: CatalogArtworkStatus] = [:]
    private var inFlight: [URL: Task<CatalogArtworkStatus, Never>] = [:]
    private var unavailableHosts: Set<String> = []

    func check(_ url: URL) async -> CatalogArtworkStatus {
        if let result = results[url] { return result }
        if let task = inFlight[url] { return await task.value }
        guard let host = url.host, !unavailableHosts.contains(host), !Task.isCancelled else { return .inconclusive }
        let session = session
        let task = Task<CatalogArtworkStatus, Never> {
            do {
                try await Task.sleep(for: .milliseconds(300))
                guard !self.unavailableHosts.contains(host) else { return .inconclusive }
                let response = try await PTLImageDownload.inspect(session: session, url: url)
                switch response.statusCode {
                case 200..<300:
                    return await PTLImageDecoder.decode(response.data, maxPixelSize: 64) != nil ? .available : .invalidImage
                case 404, 410: return .missing
                case 401, 403, 429:
                    self.block(host)
                    return .inconclusive
                default: return .inconclusive
                }
            } catch { return .inconclusive }
        }
        inFlight[url] = task
        let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        inFlight[url] = nil
        results[url] = result
        return result
    }

    private func block(_ host: String) { unavailableHosts.insert(host) }

    func finish() { session.invalidateAndCancel() }
}

struct CatalogAuditService: Sendable {
    let cards: any CardRepository
    let sets: any CardSetRepository
    let ownership: any CardOwnershipRepository

    @concurrent
    nonisolated func structural() async throws -> CatalogAuditReport {
        async let cards = cards.cardSummaries()
        async let ownership = ownership.ownerships()
        let summaries = try await cards
        let languages = Set(summaries.map(\.language)).union(CardLanguage.ownedCopyLanguages)
        var expansions: [CardSet] = []
        for language in languages.sorted() {
            try Task.checkCancellation()
            expansions += try await sets.sets(language: language)
        }
        return try await CatalogAuditReport(cards: summaries, sets: expansions, ownership: ownership)
    }

    @concurrent
    nonisolated func online(_ report: CatalogAuditReport,
                            progress: @Sendable @escaping (Int, Int) async -> Void) async throws -> CatalogAuditReport {
        let probe = CatalogArtworkProbe()
        var updated = report
        let rows = report.assets
        var completed = 0
        do {
            try await withThrowingTaskGroup(of: (Int, CatalogAuditAsset).self) { group in
                var next = 0
                func enqueue() {
                    guard next < rows.count else { return }
                    let index = next
                    next += 1
                    group.addTask {
                        try Task.checkCancellation()
                        var row = rows[index]
                        var attempts: [CatalogArtworkStatus] = []
                        for candidate in row.candidates {
                            try Task.checkCancellation()
                            let status = await probe.check(candidate)
                            attempts.append(status)
                            if status == .available { row.matchedURL = candidate; break }
                        }
                        row.status = CatalogAuditReport.artworkStatus(attempts: attempts)
                        return (index, row)
                    }
                }
                for _ in 0..<3 { enqueue() }
                while let (index, row) = try await group.next() {
                    updated.assets[index] = row
                    completed += 1
                    if completed.isMultiple(of: 100) || completed == rows.count { await progress(completed, rows.count) }
                    enqueue()
                }
            }
        } catch { await probe.finish(); throw error }
        await probe.finish()
        return updated
    }

    @concurrent
    nonisolated func export(_ report: CatalogAuditReport) async throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("catalog-audit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("catalog-audit.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(report).write(to: url, options: .atomic)
        return url
    }
}
