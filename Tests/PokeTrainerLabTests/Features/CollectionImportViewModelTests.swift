import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

@MainActor
@Suite(.serialized)
final class CollectionImportViewModelTests {
    @Test
    func test_previewDoesNotSaveAndConfirmationCannotBeRepeated() async throws {
        let url = try csvFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let repository = ImportRepositoryStub()
        let model = CollectionImportViewModel(repository: repository, fileLoader: TestCSVFileLoader(), language: .appDefault)
        await model.prepare(url: url)
        #expect((model.plan) != nil)
        #expect(!(model.didImport))
        let before = await repository.applyCount
        #expect(before == 0)
        await model.importCollection()
        await model.importCollection()
        #expect(model.didImport)
        #expect(!(model.isWorking))
        let after = await repository.applyCount
        let language = await repository.selectedLanguage
        #expect(after == 1)
        #expect(language == .appDefault)
    }

    @Test
    func test_failedSaveKeepsPreviewAvailableForRetry() async throws {
        let url = try csvFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let model = CollectionImportViewModel(
            repository: ImportRepositoryStub(fail: true), fileLoader: TestCSVFileLoader(), language: .english
        )
        await model.prepare(url: url)
        await model.importCollection()
        #expect(!(model.didImport))
        #expect((model.plan) != nil)
        #expect((model.errorMessage) != nil)
        #expect(!(model.isWorking))
    }

    private func csvFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".csv")
        try """
        Type;Locale;Id;Number;Name;Variant;Quantity
        collection;International;sv01-1;1/198;Pineco;Normal;1
        """.write(to: url, atomically: true, encoding: .utf16)
        return url
    }
}

private actor ImportRepositoryStub: CollectionImportRepository {
    let fail: Bool
    private(set) var applyCount = 0
    private(set) var selectedLanguage: CardLanguage?
    init(fail: Bool = false) {
        self.fail = fail
    }

    func prepare(_ parsed: ParsedCollectionImport, internationalLanguage: CardLanguage) async throws -> CollectionImportPlan {
        selectedLanguage = internationalLanguage
        return CollectionImportPlan(
            cards: [], ownerships: [CardOwnership(variantID: "sv01-001", copiesCount: 1)],
            issues: parsed.issues, skippedRows: parsed.skippedRows
        )
    }

    func apply(_: CollectionImportPlan) async throws {
        if fail {
            throw URLError(.cannotWriteToFile)
        }
        applyCount += 1
    }
}

private struct TestCSVFileLoader: CollectionImportFileLoading {
    func load(_ url: URL) throws -> ParsedCollectionImport {
        let text = try String(contentsOf: url, encoding: .utf16)
        return try ParseCollectionCSVUseCase().execute(text)
    }
}
