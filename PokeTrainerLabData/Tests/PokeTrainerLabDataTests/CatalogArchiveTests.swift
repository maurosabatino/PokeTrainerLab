import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
struct CatalogArchiveTests {
    @Test
    func bundledArchiveValidatesAllShardsAndResourceManifests() throws {
        let archive = try CatalogArchive.bundled()
        #expect(archive.index.paper.setCount == 387)
        #expect(archive.index.paper.cardCount == 51_257)
        #expect(archive.index.artwork.sets.count == 457)
        #expect(archive.index.pocket.sets.count == 28)
        #expect(try CatalogResourceValidation.validateBundledCatalog().count == 2)
    }

    @Test
    func pocketIndexIsLightweightAndSingleSetMatchesFullCatalog() async throws {
        let repository = BundledPocketCatalogRepository()
        let summaries = try await repository.catalogSummaries()
        #expect(summaries.sets.count == 28)
        #expect(summaries.sets.reduce(0) { $0 + $1.cardCount } == 4_723)
        #expect(summaries.sets.allSatisfy { $0.cards.isEmpty })
        let c2 = try #require(try await repository.set(code: "C2"))
        #expect(c2.cards.count == 132)
        let metadata = try #require(summaries.sets.first { $0.code == "C2" })
        #expect(c2.cardCount == metadata.cardCount)
        #expect(c2.logoCandidates == metadata.logoCandidates)
        #expect(try await repository.set(code: "not-a-real-set") == nil)
    }

    @Test
    func tamperedShardAndTraversalRejectedBeforeDecoding() throws {
        let archive = try CatalogArchive.bundled()
        let source = try #require(archive.index.pocket.sets.first { $0.metadata.code == "C2" })
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: archive.root.appendingPathComponent("index.json"), to: root.appendingPathComponent("index.json"))
        let dest = root.appendingPathComponent(source.file.path)
        try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        var bytes = try archive.data(source.file)
        bytes[bytes.startIndex] = 0x20
        try bytes.write(to: dest)
        let staged = try CatalogArchive(root: root)
        #expect(throws: (any Error).self) { _ = try staged.pocketSet(code: "C2") }
        #expect(throws: (any Error).self) {
            _ = try staged.data(.init(path: "../index.json", size: source.file.size, sha256: source.file.sha256))
        }
    }
}
