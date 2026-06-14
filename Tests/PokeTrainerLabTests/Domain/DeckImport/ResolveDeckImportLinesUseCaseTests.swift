import XCTest
@testable import PokeTrainerLab

final class ResolveDeckImportLinesUseCaseTests: XCTestCase {
    func test_execute_resolvesBySetCodeAndCollectorNumber() async throws {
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

        let result = try await sut.execute(
            lines: lines,
            repository: CatalogStubCardRepository(catalog: catalog),
            language: .appDefault
        )

        XCTAssertEqual(result.resolvedLines.count, 1)
        XCTAssertEqual(result.resolvedLines.first?.card.id, "por_62")
        XCTAssertEqual(result.issues, [])
    }

    func test_execute_reportsCardNotFound() async throws {
        let sut = ResolveDeckImportLinesUseCase()

        let result = try await sut.execute(
            lines: [
                DeckImportLine(
                    quantity: 1,
                    name: "Unknown Card",
                    setCode: "ABC",
                    collectorNumber: "1",
                    section: .pokemon
                )
            ],
            repository: CatalogStubCardRepository(catalog: []),
            language: .appDefault
        )

        XCTAssertEqual(result.resolvedLines.count, 0)

        guard case .cardNotFound = result.issues.first else {
            return XCTFail("Expected cardNotFound issue")
        }
    }

    func test_execute_reportsNameMismatchAsWarningIssue() async throws {
        let sut = ResolveDeckImportLinesUseCase()

        // Card is found via deckLimitID lookup (import name == deckLimitID),
        // but the resolved card's actual display name differs → nameMismatch.
        let catalog = [
            TestPokemonCardFactory.make(
                id: "por_62",
                name: "Meowth ex",
                cardType: .pokemon,
                setCode: "POR",
                collectorNumber: "62",
                functionalCardID: "tcgl_archetype_meowth_ex",
                deckLimitID: "Mauzi ex"
            )
        ]

        let result = try await sut.execute(
            lines: [
                DeckImportLine(
                    quantity: 1,
                    name: "Mauzi ex",
                    setCode: "POR",
                    collectorNumber: "62",
                    section: .pokemon
                )
            ],
            repository: CatalogStubCardRepository(catalog: catalog),
            language: .appDefault
        )

        XCTAssertEqual(result.resolvedLines.count, 1)

        guard case let .nameMismatch(line, resolvedCardName) = result.issues.first else {
            return XCTFail("Expected nameMismatch issue")
        }

        XCTAssertEqual(line.name, "Mauzi ex")
        XCTAssertEqual(resolvedCardName, "Meowth ex")
    }
}

private final class CatalogStubCardRepository: CardRepository {
    private let catalog: [PokemonCard]

    init(catalog: [PokemonCard]) {
        self.catalog = catalog
    }

    func cards() async throws -> [PokemonCard] {
        catalog
    }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        catalog.filter { $0.setCode == set.code }
    }

    func card(id: PokemonCard.ID) async throws -> PokemonCard {
        guard let card = catalog.first(where: { $0.id == id }) else {
            throw CatalogStubError.notFound
        }
        return card
    }

    func cards(matchingDeckLimitID deckLimitID: String, language _: CardLanguage) async throws -> [PokemonCard] {
        catalog.filter { $0.identity.deckLimitID == deckLimitID }
    }

    func cards(matchingName name: String, language _: CardLanguage) async throws -> [PokemonCard] {
        catalog.filter { $0.name == name }
    }

    private enum CatalogStubError: Error { case notFound }
}
