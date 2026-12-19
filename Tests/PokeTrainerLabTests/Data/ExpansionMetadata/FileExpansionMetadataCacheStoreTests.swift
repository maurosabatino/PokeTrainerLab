import XCTest
@testable import PokeTrainerLab
import PokeTrainerLabDomain
import PokeTrainerLabData

final class FileExpansionMetadataCacheStoreTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
        temporaryDirectory = nil
    }

    func test_metadata_returnsSavedMetadataWhenHashMatches() async throws {
        let sut = FileExpansionMetadataCacheStore(
            directoryURL: temporaryDirectory
        )

        let set = makeSet(hash: "hash-1")
        let metadata = ExpansionComputedMetadata(
            setID: set.id,
            setHash: "hash-1",
            regularSlotsCount: 88,
            masterVariantsCount: 203,
            releaseDate: nil,
            computedAt: Date(timeIntervalSince1970: 100)
        )

        try await sut.save(metadata, for: set)

        let loadedMetadata = try await sut.metadata(for: set)

        XCTAssertEqual(loadedMetadata, metadata)
    }

    func test_metadata_returnsNilWhenHashDoesNotMatch() async throws {
        let sut = FileExpansionMetadataCacheStore(
            directoryURL: temporaryDirectory
        )

        let oldSet = makeSet(hash: "old-hash")
        let updatedSet = makeSet(hash: "new-hash")

        let metadata = ExpansionComputedMetadata(
            setID: oldSet.id,
            setHash: "old-hash",
            regularSlotsCount: 88,
            masterVariantsCount: 203,
            releaseDate: nil,
            computedAt: Date(timeIntervalSince1970: 100)
        )

        try await sut.save(metadata, for: oldSet)

        let loadedMetadata = try await sut.metadata(for: updatedSet)

        XCTAssertNil(loadedMetadata)
    }

    func test_metadata_returnsNilWhenNoFileExists() async throws {
        let sut = FileExpansionMetadataCacheStore(
            directoryURL: temporaryDirectory
        )

        let metadata = try await sut.metadata(
            for: makeSet(hash: "hash")
        )

        XCTAssertNil(metadata)
    }

    // Regression 2026-12-19: metadata computed before the download
    // (zero slots, empty hash) stuck forever, rendering `0 / 0`.
    func test_metadata_rejectsStaleZeroSlotsForNonEmptySet() async throws {
        let sut = FileExpansionMetadataCacheStore(directoryURL: temporaryDirectory)
        let set = makeSet(hash: "")
        let stale = ExpansionComputedMetadata(
            setID: set.id, setHash: "", regularSlotsCount: 0,
            masterVariantsCount: 0, releaseDate: nil,
            computedAt: Date(timeIntervalSince1970: 100)
        )
        try await sut.save(stale, for: set)
        let loaded = try await sut.metadata(for: set)
        XCTAssertNil(loaded)
    }

    private func makeSet(hash: String) -> CardSet {
        CardSet(
            id: "me3_it-IT",
            code: "me3",
            name: "Megaevoluzione - Equilibrio Perfetto",
            abbreviation: "POR",
            language: CardLanguage(identifier: "it-IT"),
            recordsCount: 203,
            resourcePath: "v0.1.9.12/me3.it-IT.json",
            hash: hash,
            logoURL: nil,
            symbolURL: nil,
            seriesID: "",
            sortOrder: 0
        )
    }
}
