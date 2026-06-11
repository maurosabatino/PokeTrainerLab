import XCTest
@testable import PokeTrainerLab

final class ResolveDeckImportLinesUseCaseTests: XCTestCase {
    func test_execute_resolvesBySetCodeAndCollectorNumber() {
        let sut = ResolveDeckImportLinesUseCase()

        let catalog = [
            TestPokemonCardFactory.make(
                id: "por_62",
                name: "Meowth ex",
                cardType: .pokemon,
                setCode: "POR",
                collectorNumber: "62",
                functionalCardID: "tcgl_archetype_meowth_ex",
                deckLimitID: "decklimit_pokemon_meowth-ex"
            )
        ]

        let lines = [
            DeckImportLine(
                quantity: 1,
                name: "Meowth ex",
                setCode: "POR",
                collectorNumber: "62",
                section: .pokemon
            )
        ]

        let result = sut.execute(lines: lines, catalog: catalog)

        XCTAssertEqual(result.resolvedLines.count, 1)
        XCTAssertEqual(result.resolvedLines.first?.card.id, "por_62")
        XCTAssertEqual(result.issues, [])
    }

    func test_execute_reportsCardNotFound() {
        let sut = ResolveDeckImportLinesUseCase()

        let result = sut.execute(
            lines: [
                DeckImportLine(
                    quantity: 1,
                    name: "Unknown Card",
                    setCode: "ABC",
                    collectorNumber: "1",
                    section: .pokemon
                )
            ],
            catalog: []
        )

        XCTAssertEqual(result.resolvedLines.count, 0)

        guard case .cardNotFound = result.issues.first else {
            return XCTFail("Expected cardNotFound issue")
        }
    }

    func test_execute_reportsNameMismatchAsWarningIssue() {
        let sut = ResolveDeckImportLinesUseCase()

        let catalog = [
            TestPokemonCardFactory.make(
                id: "por_62",
                name: "Meowth ex",
                cardType: .pokemon,
                setCode: "POR",
                collectorNumber: "62",
                functionalCardID: "tcgl_archetype_meowth_ex",
                deckLimitID: "decklimit_pokemon_meowth-ex"
            )
        ]

        let result = sut.execute(
            lines: [
                DeckImportLine(
                    quantity: 1,
                    name: "Mauzi ex",
                    setCode: "POR",
                    collectorNumber: "62",
                    section: .pokemon
                )
            ],
            catalog: catalog
        )

        XCTAssertEqual(result.resolvedLines.count, 1)

        guard case let .nameMismatch(line, resolvedCardName) = result.issues.first else {
            return XCTFail("Expected nameMismatch issue")
        }

        XCTAssertEqual(line.name, "Mauzi ex")
        XCTAssertEqual(resolvedCardName, "Meowth ex")
    }
}
