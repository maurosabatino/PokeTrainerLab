import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class ResolveDeckImportLinesUseCaseTests {
    private let useCase = ResolveDeckImportLinesUseCase()

    private func line(_ name: String, setCode: String, collectorNumber: String) -> DeckImportLine {
        DeckImportLine(
            quantity: 4, name: name, setCode: setCode,
            collectorNumber: collectorNumber, section: .pokemon
        )
    }

    @Test
    func test_happyPath_resolvesLines() async throws {
        let pikachu = TestCardFactory.make(.init(
            id: "pal-001", name: "Pikachu", setCode: "pal", setAbbreviation: "PAL",
            collectorNumberFull: "001/200", collectorNumberNumerator: "001"
        ))
        let repository = InMemoryCardRepository(cards: [pikachu])
        let result = try await useCase.execute(
            lines: [line("Pikachu", setCode: "PAL", collectorNumber: "001")],
            repository: repository, language: .english
        )
        #expect((result.resolvedLines.count) == 1)
        #expect((result.resolvedLines.first?.card.id) == "pal-001")
        #expect(result.issues.isEmpty)
    }

    @Test
    func test_unknownSet_producesSetNotInCatalogIssue() async throws {
        let repository = InMemoryCardRepository(cards: [], knownAbbreviations: [])
        let importLine = line("X", setCode: "BRS", collectorNumber: "1")
        let result = try await useCase.execute(
            lines: [importLine], repository: repository, language: .english
        )
        #expect(result.resolvedLines.isEmpty)
        #expect((result.issues) == [.setNotInCatalog(line: importLine)])
    }

    @Test
    func test_knownSetButMissingCard_producesCardNotFoundIssue() async throws {
        let repository = InMemoryCardRepository(cards: [], knownAbbreviations: ["BRS"])
        let importLine = line("Ghost", setCode: "BRS", collectorNumber: "99")
        let result = try await useCase.execute(
            lines: [importLine], repository: repository, language: .english
        )
        #expect(result.resolvedLines.isEmpty)
        #expect((result.issues) == [.cardNotFound(line: importLine)])
    }

    @Test
    func test_nameMismatch_producesWarningButResolves() async throws {
        let card = TestCardFactory.make(.init(
            id: "pal-001", name: "Pikachu", setCode: "pal", setAbbreviation: "PAL",
            collectorNumberFull: "001/200", collectorNumberNumerator: "001"
        ))
        let repository = InMemoryCardRepository(cards: [card])
        let importLine = line("WrongName", setCode: "PAL", collectorNumber: "001")
        let result = try await useCase.execute(
            lines: [importLine], repository: repository, language: .english
        )
        #expect((result.resolvedLines.count) == 1)
        #expect((result.issues) == [.nameMismatch(line: importLine, resolvedCardName: "Pikachu")])
    }

    @Test
    func test_prefersNonFoilVariant() async throws {
        let nonFoil = TestCardFactory.make(.init(
            id: "pal-001-rg", name: "Pikachu", setCode: "pal", setAbbreviation: "PAL",
            collectorNumberFull: "001/200", collectorNumberNumerator: "001"
        ))
        let foil = TestCardFactory.make(.init(
            id: "pal-001-rv", name: "Pikachu", setCode: "pal", setAbbreviation: "PAL",
            collectorNumberFull: "001/200", collectorNumberNumerator: "001",
            foil: CardFoil(type: "reverse", mask: "reverse")
        ))
        let repository = InMemoryCardRepository(cards: [foil, nonFoil])
        let result = try await useCase.execute(
            lines: [line("Pikachu", setCode: "PAL", collectorNumber: "001")],
            repository: repository, language: .english
        )
        #expect((result.resolvedLines.first?.card.id) == "pal-001-rg")
    }
}
