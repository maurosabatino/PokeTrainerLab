import Foundation
import Observation
import PokeTrainerLabData
import PokeTrainerLabDomain

/// Mac-only navigation state; repositories, catalog seed and card identity remain in SPM.
@MainActor @Observable
final class MacWorkspaceModel {
    enum Destination: Hashable {
        case expansion(CardSet)
        case decks
    }

    struct SeriesGroup: Identifiable {
        let series: Series
        let sets: [CardSet]
        var id: String { series.id }
    }

    private(set) var groups: [CardLanguage: [SeriesGroup]] = [:]
    private(set) var cards: [CardSummary] = []
    private(set) var decks: [Deck] = []
    private(set) var loading = true
    private(set) var loadingSelection = false
    private(set) var error: String?
    private(set) var selectionError: String?
    private(set) var counts: [String: Int] = [:]
    private var services: Services?
    private var startInProgress = false

    private struct Services: Sendable {
        let cards: any CardRepository
        let sets: any CardSetRepository
        let decks: any DeckRepository
        let database: AppDatabase

        static func open() async throws -> Services {
            let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
                .appendingPathComponent("PokeTrainerLabMac", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let database = try AppDatabase.onDisk(at: root.appendingPathComponent("catalog.sqlite"))
            _ = try await CatalogSnapshotSeeder.seedBundledIfEmpty(in: database)
            return Services(cards: database.cardRepository, sets: database.cardSetRepository,
                            decks: FileDeckRepository(fileURL: root.appendingPathComponent("Decks/decks.json")),
                            database: database)
        }
    }

    func start() async {
        guard services == nil, !startInProgress else { return }
        startInProgress = true
        loading = true
        error = nil
        defer { startInProgress = false; loading = false }
        do {
            let opened = try await Task.detached(priority: .userInitiated) { try await Services.open() }.value
            let languages: [CardLanguage] = [.italian, .japanese]
            var catalog: [CardLanguage: [SeriesGroup]] = [:]
            for language in languages {
                let rows = try await opened.sets.setsBySeries(language: language)
                catalog[language] = rows.sorted { $0.0.sortOrder > $1.0.sortOrder }.map {
                    SeriesGroup(series: $0.0, sets: $0.1.sorted { ($0.releaseDate ?? "", $0.sortOrder) > ($1.releaseDate ?? "", $1.sortOrder) })
                }
            }
            let counts = try await opened.database.cardCountByLanguage()
            try Task.checkCancellation()
            services = opened
            self.counts = counts
            groups = catalog
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }

    func load(_ destination: Destination?) async {
        cards = []
        decks = []
        selectionError = nil
        loadingSelection = false
        guard let services, let destination else { return }
        loadingSelection = true
        defer { if !Task.isCancelled { loadingSelection = false } }
        do {
            switch destination {
            case let .expansion(set):
                let rows = try await services.cards.cardSummaries(set: set)
                let ordered = await Task.detached(priority: .userInitiated) {
                    rows.sorted {
                        if $0.collectorNumber != $1.collectorNumber {
                            return $0.collectorNumber.precedes($1.collectorNumber)
                        }
                        return $0.id < $1.id
                    }
                }.value
                try Task.checkCancellation()
                cards = ordered
            case .decks:
                let items = try await services.decks.decks()
                try Task.checkCancellation()
                decks = items
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            selectionError = error.localizedDescription
        }
    }

    func deckCards(_ deck: Deck) async throws -> [CardSummary] {
        guard let services else { return [] }
        return try await services.cards.cardSummaries(variantIDs: deck.cards.map(\.variantID))
    }
}
