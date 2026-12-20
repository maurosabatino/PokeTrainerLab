import Foundation
import PokeTrainerLabDomain

/// Lightweight persisted Pokédex snapshot: one summary row per species
/// (dex number, names, card/owned counts) plus the catalog totals, with
/// no printings and no cards. It exists so the first Pokédex opening of
/// a launch can render after an asynchronous disk read instead of waiting for the full catalog
/// (preferred language + Japanese + ownership) to rebuild; the view
/// model always refreshes in the background and re-saves, so the
/// snapshot is a launch cache, never a source of truth.
struct PokedexSnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1
    /// Hard caps, enforced on save and re-checked on load: a corrupt or
    /// runaway file is ignored (skeleton + full load) rather than
    /// decoded into memory unchecked. Real catalogs are ~1k species.
    static let maxSpecies = 4096
    static let maxSearchableNamesPerSpecies = 32
    static let maxNameLength = 128
    static let maxFileBytes = 4 * 1024 * 1024

    struct Species: Codable, Equatable, Sendable {
        let dexID: Int
        let displayName: String
        let searchableNames: [String]
        let printingsCount: Int
        let cardCount: Int
        let ownedPrintingsCount: Int
        let ownedCopies: Int
    }

    let version: Int
    /// Preferred card language the catalog was built for; nil means the
    /// build had no preferred language (whole local catalog). A snapshot
    /// saved for another language is stale and must not be shown.
    let languageIdentifier: String?
    let pokemonCardsWithoutDexID: Int
    let pokemonCardsTotal: Int
    let species: [Species]

    init(
        version: Int,
        languageIdentifier: String?,
        pokemonCardsWithoutDexID: Int,
        pokemonCardsTotal: Int,
        species: [Species]
    ) {
        self.version = version
        self.languageIdentifier = languageIdentifier
        self.pokemonCardsWithoutDexID = pokemonCardsWithoutDexID
        self.pokemonCardsTotal = pokemonCardsTotal
        self.species = species
    }

    init(catalog: PokedexCatalog, language: CardLanguage?) {
        version = Self.currentVersion
        languageIdentifier = language?.identifier
        pokemonCardsWithoutDexID = catalog.pokemonCardsWithoutDexID
        pokemonCardsTotal = catalog.pokemonCardsTotal
        species = catalog.species.prefix(Self.maxSpecies).map { entry in
            Species(
                dexID: entry.dexID,
                displayName: entry.displayName,
                searchableNames: Self.cappedNames(
                    entry.searchableNames,
                    displayName: entry.displayName,
                    limit: Self.maxSearchableNamesPerSpecies
                ),
                printingsCount: entry.printingsCount,
                cardCount: entry.cardCount,
                ownedPrintingsCount: entry.ownedPrintingsCount,
                ownedCopies: entry.ownedCopies
            )
        }
    }

    /// Summary-only catalog for instant display; printings arrive with
    /// the background refresh that replaces this wholesale.
    func makeCatalog() -> PokedexCatalog {
        PokedexCatalog(
            species: species.map { entry in
                PokedexSpecies(
                    dexID: entry.dexID,
                    displayName: entry.displayName,
                    searchableNames: entry.searchableNames,
                    printings: [],
                    summary: PokedexSpeciesSummary(
                        printingsCount: entry.printingsCount,
                        cardCount: entry.cardCount,
                        ownedPrintingsCount: entry.ownedPrintingsCount,
                        ownedCopies: entry.ownedCopies
                    )
                )
            },
            pokemonCardsWithoutDexID: pokemonCardsWithoutDexID,
            pokemonCardsTotal: pokemonCardsTotal
        )
    }

    /// Version and language must match the current build exactly;
    /// anything else is stale. Counts are sanity-checked so a tampered
    /// or truncated file cannot surface impossible totals.
    func isValid(for language: CardLanguage?) -> Bool {
        guard version == Self.currentVersion,
              languageIdentifier == language?.identifier,
              species.count <= Self.maxSpecies,
              pokemonCardsWithoutDexID >= 0,
              pokemonCardsTotal >= pokemonCardsWithoutDexID
        else { return false }
        var seenDexIDs: Set<Int> = []
        for entry in species {
            guard entry.dexID > 0,
                  seenDexIDs.insert(entry.dexID).inserted,
                  !entry.displayName.isEmpty,
                  entry.displayName.count <= Self.maxNameLength,
                  entry.searchableNames.count <= Self.maxSearchableNamesPerSpecies,
                  entry.searchableNames.allSatisfy({ !$0.isEmpty && $0.count <= Self.maxNameLength }),
                  entry.printingsCount >= 0,
                  entry.cardCount >= entry.printingsCount,
                  entry.ownedPrintingsCount >= 0,
                  entry.ownedPrintingsCount <= entry.printingsCount,
                  entry.ownedCopies >= 0
            else { return false }
        }
        return true
    }

    /// Same snapshot with fewer searchable names per species, used to
    /// fit the byte cap without dropping species or counts.
    func cappingSearchableNames(to limit: Int) -> PokedexSnapshot {
        PokedexSnapshot(
            version: version,
            languageIdentifier: languageIdentifier,
            pokemonCardsWithoutDexID: pokemonCardsWithoutDexID,
            pokemonCardsTotal: pokemonCardsTotal,
            species: species.map { entry in
                Species(
                    dexID: entry.dexID,
                    displayName: entry.displayName,
                    searchableNames: Self.cappedNames(
                        entry.searchableNames,
                        displayName: entry.displayName,
                        limit: limit
                    ),
                    printingsCount: entry.printingsCount,
                    cardCount: entry.cardCount,
                    ownedPrintingsCount: entry.ownedPrintingsCount,
                    ownedCopies: entry.ownedCopies
                )
            }
        )
    }

    /// Shortest names first (the display name always survives), stored
    /// sorted so equal catalogs encode to equal files.
    private static func cappedNames(_ names: [String], displayName: String, limit: Int) -> [String] {
        var pool = Set(names.filter { !$0.isEmpty && $0.count <= maxNameLength })
        if !displayName.isEmpty { pool.insert(displayName) }
        let shortest = pool.sorted {
            $0.count == $1.count ? $0 < $1 : $0.count < $1.count
        }
        var kept = Set(shortest.prefix(max(1, limit)))
        if !displayName.isEmpty { kept.insert(displayName) }
        return kept.sorted()
    }
}

/// JSON file store for `PokedexSnapshot` in Application Support.
/// Writes are atomic (write-then-rename via `Data.write(.atomic)`), so
/// a kill mid-save leaves either the old snapshot or the new one.
struct PokedexSnapshotStore: Sendable {
    let fileURL: URL

    static func applicationSupport() -> PokedexSnapshotStore {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory
        return PokedexSnapshotStore(
            fileURL: base
                .appendingPathComponent("Pokedex", isDirectory: true)
                .appendingPathComponent("pokedex-snapshot.json")
        )
    }

    /// Nil when there is no snapshot, it is oversized/corrupt, or it is
    /// stale for `language` (version or language mismatch). Never throws:
    /// every failure degrades to the skeleton + full load path.
    func load(language: CardLanguage?) -> PokedexSnapshot? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let size = attributes[.size] as? NSNumber,
              size.intValue <= PokedexSnapshot.maxFileBytes,
              let data = try? Data(contentsOf: fileURL),
              data.count <= PokedexSnapshot.maxFileBytes,
              let snapshot = try? JSONDecoder().decode(PokedexSnapshot.self, from: data),
              snapshot.isValid(for: language)
        else { return nil }
        return snapshot
    }

    func save(_ snapshot: PokedexSnapshot) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var data = try encoder.encode(snapshot)
        if data.count > PokedexSnapshot.maxFileBytes {
            data = try encoder.encode(snapshot.cappingSearchableNames(to: 8))
        }
        if data.count > PokedexSnapshot.maxFileBytes {
            data = try encoder.encode(snapshot.cappingSearchableNames(to: 1))
        }
        guard data.count <= PokedexSnapshot.maxFileBytes else {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: .atomic)
        // Rebuildable launch cache: keep it out of backups.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = fileURL
        try? url.setResourceValues(values)
    }
}
