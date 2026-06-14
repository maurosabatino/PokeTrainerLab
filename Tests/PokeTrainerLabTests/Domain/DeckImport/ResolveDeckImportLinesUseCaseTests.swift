import XCTest
@testable import PokeTrainerLab

final class ResolveDeckImportLinesUseCaseTests: XCTestCase {

    // MARK: - Happy path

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
            repository: CatalogStubCardRepository(catalog: catalog, knownSets: ["POR"]),
            language: .appDefault
        )

        XCTAssertEqual(result.resolvedLines.count, 1)
        XCTAssertEqual(result.resolvedLines.first?.card.id, "por_62")
        XCTAssertEqual(result.issues, [])
    }

    // When multiple variants exist (regular + foil), the non-foil variant is preferred.
    func test_execute_prefersNonFoilVariant() async throws {
        let sut = ResolveDeckImportLinesUseCase()

        let regular = TestPokemonCardFactory.make(
            id: "por_62",
            name: "Meowth ex",
            cardType: .pokemon,
            setCode: "POR",
            collectorNumber: "62",
            functionalCardID: "tcgl_archetype_meowth_ex",
            deckLimitID: "decklimit_pokemon_meowth-ex",
            foil: nil
        )
        let reverseHolo = TestPokemonCardFactory.make(
            id: "por_62_ph",
            name: "Meowth ex",
            cardType: .pokemon,
            setCode: "POR",
            collectorNumber: "62",
            functionalCardID: "tcgl_archetype_meowth_ex",
            deckLimitID: "decklimit_pokemon_meowth-ex",
            foil: CardFoil(type: "HOLOFOIL", mask: "REVERSE")
        )

        let result = try await sut.execute(
            lines: [DeckImportLine(quantity: 1, name: "Meowth ex", setCode: "POR", collectorNumber: "62", section: .pokemon)],
            repository: CatalogStubCardRepository(catalog: [regular, reverseHolo], knownSets: ["POR"]),
            language: .appDefault
        )

        XCTAssertEqual(result.resolvedLines.first?.card.id, "por_62")
        XCTAssertEqual(result.issues, [])
    }

    // MARK: - Issue: nameMismatch

    // The card is resolved correctly by (setAbbr, collectorNumber), but the name in the
    // import (e.g. localized German or Italian) differs from the DB name → nameMismatch warning.
    func test_execute_reportsNameMismatchWhenImportedNameDiffers() async throws {
        let sut = ResolveDeckImportLinesUseCase()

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
            lines: [DeckImportLine(quantity: 1, name: "Mauzi ex", setCode: "POR", collectorNumber: "62", section: .pokemon)],
            repository: CatalogStubCardRepository(catalog: catalog, knownSets: ["POR"]),
            language: .appDefault
        )

        XCTAssertEqual(result.resolvedLines.count, 1)

        guard case let .nameMismatch(line, resolvedCardName) = result.issues.first else {
            return XCTFail("Expected nameMismatch issue")
        }

        XCTAssertEqual(line.name, "Mauzi ex")
        XCTAssertEqual(resolvedCardName, "Meowth ex")
    }

    // MARK: - Issue: cardNotFound

    // The set is in the catalog but no card has the given collector number.
    func test_execute_reportsCardNotFoundWhenCollectorNumberMissing() async throws {
        let sut = ResolveDeckImportLinesUseCase()

        let result = try await sut.execute(
            lines: [DeckImportLine(quantity: 1, name: "Unknown Card", setCode: "POR", collectorNumber: "999", section: .pokemon)],
            repository: CatalogStubCardRepository(catalog: [], knownSets: ["POR"]),
            language: .appDefault
        )

        XCTAssertEqual(result.resolvedLines.count, 0)

        guard case .cardNotFound = result.issues.first else {
            return XCTFail("Expected cardNotFound issue")
        }
    }

    // MARK: - Issue: setNotInCatalog

    // The set abbreviation is not present in the catalog (e.g. BRS, GRI — older generations).
    func test_execute_reportsSetNotInCatalogForUnknownAbbreviation() async throws {
        let sut = ResolveDeckImportLinesUseCase()

        let result = try await sut.execute(
            lines: [DeckImportLine(quantity: 1, name: "Rare Candy", setCode: "GRI", collectorNumber: "165", section: .trainer)],
            repository: CatalogStubCardRepository(catalog: [], knownSets: []),
            language: .appDefault
        )

        XCTAssertEqual(result.resolvedLines.count, 0)

        guard case .setNotInCatalog = result.issues.first else {
            return XCTFail("Expected setNotInCatalog issue")
        }
    }

    // A deck can mix resolvable and unresolvable cards; resolution continues for all lines.
    func test_execute_continuesResolutionAfterSetNotInCatalog() async throws {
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
            DeckImportLine(quantity: 4, name: "Rare Candy", setCode: "GRI", collectorNumber: "165", section: .trainer),
            DeckImportLine(quantity: 1, name: "Meowth ex", setCode: "POR", collectorNumber: "62", section: .pokemon)
        ]

        let result = try await sut.execute(
            lines: lines,
            repository: CatalogStubCardRepository(catalog: catalog, knownSets: ["POR"]),
            language: .appDefault
        )

        XCTAssertEqual(result.resolvedLines.count, 1)
        XCTAssertEqual(result.resolvedLines.first?.card.id, "por_62")
        XCTAssertEqual(result.issues.count, 1)

        guard case .setNotInCatalog = result.issues.first else {
            return XCTFail("Expected setNotInCatalog issue")
        }
    }
}

// MARK: - Test stub

private final class CatalogStubCardRepository: CardRepository {
    private let catalog: [PokemonCard]
    /// Set abbreviations considered present in the catalog. If an abbreviation is
    /// not in this set, `cards(setAbbreviation:collectorNumber:language:)` throws
    /// `CardRepositoryError.setNotInCatalog`.
    private let knownSets: Set<String>

    init(catalog: [PokemonCard], knownSets: Set<String>) {
        self.catalog = catalog
        self.knownSets = knownSets
    }

    func cards() async throws -> [PokemonCard] { catalog }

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

    func cards(setAbbreviation: String, collectorNumber: String, language _: CardLanguage) async throws -> [PokemonCard] {
        guard knownSets.contains(setAbbreviation) else {
            throw CardRepositoryError.setNotInCatalog(abbreviation: setAbbreviation)
        }
        return catalog.filter {
            $0.setCode == setAbbreviation && $0.collectorNumber.numerator == collectorNumber
        }
    }

    private enum CatalogStubError: Error { case notFound }
}
