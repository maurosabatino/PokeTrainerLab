import XCTest
@testable import PokeTrainerLabDomain

final class ScannedCardTests: XCTestCase {

    private let parser = ParseScannedCardTextUseCase()
    private let matcher = MatchScannedCardUseCase()

    // MARK: - Parser

    func test_parse_setAbbreviationAndCollectorNumber() {
        let reference = parser.execute(lines: ["Charizard ex", "OBF 125/197"])
        XCTAssertEqual(reference.setAbbreviation, "OBF")
        XCTAssertEqual(reference.collectorNumerator, "125")
        XCTAssertEqual(reference.collectorDenominator, "197")
        XCTAssertEqual(reference.nameCandidates, ["Charizard ex"])
        XCTAssertTrue(reference.hasSetAndNumber)
    }

    func test_parse_numberOnlyWithSpacesAndLeadingZeros() {
        let reference = parser.execute(lines: ["Pikachu", "025 / 198"])
        XCTAssertNil(reference.setAbbreviation)
        XCTAssertEqual(reference.collectorNumerator, "025")
        XCTAssertEqual(reference.collectorDenominator, "198")
    }

    func test_parse_trainerGalleryNumber() {
        let reference = parser.execute(lines: ["TG12/TG30"])
        XCTAssertEqual(reference.collectorNumerator, "TG12")
        XCTAssertEqual(reference.collectorDenominator, "TG30")
    }

    func test_parse_abbreviationOnSeparateLine() {
        let reference = parser.execute(lines: ["Mew ex", "MEW", "151/165"])
        XCTAssertEqual(reference.setAbbreviation, "MEW")
        XCTAssertEqual(reference.collectorNumerator, "151")
    }

    func test_parse_promoCodeWithoutDenominator() {
        let reference = parser.execute(lines: ["Pikachu", "SWSH262"])
        XCTAssertEqual(reference.setAbbreviation, "SWSH")
        XCTAssertEqual(reference.collectorNumerator, "262")
        XCTAssertNil(reference.collectorDenominator)
    }

    func test_parse_dropsBoilerplateFromNameCandidates() {
        let reference = parser.execute(lines: [
            "Pokémon", "Basic", "Bulbasaur", "HP 70", "Weakness", "Illus. Mitsuhiro Arita"
        ])
        XCTAssertEqual(reference.nameCandidates, ["Bulbasaur"])
    }

    func test_parse_emptyInputIsEmptyReference() {
        XCTAssertTrue(parser.execute(lines: []).isEmpty)
        XCTAssertTrue(parser.execute(lines: ["  ", ""]).isEmpty)
    }

    func test_parse_lowercaseSetAbbreviationIsNormalized() {
        let reference = parser.execute(lines: ["Charizard ex", "obf 125/197"])
        XCTAssertEqual(reference.setAbbreviation, "OBF")
        XCTAssertEqual(reference.collectorNumerator, "125")
    }

    func test_parse_hpTokenIsNotASetAbbreviation() {
        let reference = parser.execute(lines: ["Pikachu", "HP 025/198"])
        XCTAssertNil(reference.setAbbreviation)
        XCTAssertEqual(reference.collectorNumerator, "025")
    }

    func test_parse_yearRangeIsNotACollectorCode() {
        let reference = parser.execute(lines: ["Pikachu", "©2023/2024 Nintendo"])
        XCTAssertNil(reference.collectorNumerator)
    }

    // MARK: - Matching

    private func card(
        id: String,
        name: String,
        setAbbreviation: String,
        numerator: String,
        denominator: String = "197"
    ) -> PokemonCard {
        TestCardFactory.make(.init(
            id: id,
            name: name,
            setCode: setAbbreviation.lowercased(),
            setAbbreviation: setAbbreviation,
            collectorNumberFull: "\(numerator)/\(denominator)",
            collectorNumberNumerator: numerator,
            collectorNumberDenominator: denominator,
            collectorNumberNumeric: Int(numerator)
        ))
    }

    func test_match_setAndNumberIsExact() {
        let target = card(id: "a", name: "Charizard ex", setAbbreviation: "OBF", numerator: "125")
        let other = card(id: "b", name: "Charizard ex", setAbbreviation: "MEW", numerator: "125")
        let reference = parser.execute(lines: ["OBF 125/197"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [other, target])
        XCTAssertEqual(matches.map(\.card.id), ["a"])
        XCTAssertEqual(matches.first?.confidence, .setAndNumber)
    }

    func test_match_leadingZerosAreNormalized() {
        let target = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25", denominator: "198")
        let reference = parser.execute(lines: ["SVI 025/198"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [target])
        XCTAssertEqual(matches.map(\.card.id), ["a"])
        XCTAssertEqual(matches.first?.confidence, .setAndNumber)
    }

    func test_match_numberAndNameDisambiguatesWithoutSet() {
        let target = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25", denominator: "198")
        let other = card(id: "b", name: "Raichu", setAbbreviation: "PAL", numerator: "25", denominator: "193")
        let reference = parser.execute(lines: ["Pikachu", "25/198"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [other, target])
        XCTAssertEqual(matches.map(\.card.id), ["a"])
        XCTAssertEqual(matches.first?.confidence, .numberAndName)
    }

    func test_match_nameOnlyProposesEveryPrinting() {
        let first = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25")
        let second = card(id: "b", name: "Pikachu", setAbbreviation: "PAL", numerator: "62")
        let reference = parser.execute(lines: ["Pikachu"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [first, second])
        XCTAssertEqual(Set(matches.map(\.card.id)), ["a", "b"])
        XCTAssertTrue(matches.allSatisfy { $0.confidence == .nameOnly })
    }

    func test_match_wrongNumberRejectsNameOnlyEvidence() {
        let target = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25")
        let reference = parser.execute(lines: ["Pikachu", "999/198"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [target])
        XCTAssertTrue(matches.isEmpty)
    }

    func test_match_noCatalogCardReturnsEmpty() {
        let reference = parser.execute(lines: ["OBF 125/197"])
        XCTAssertTrue(matcher.execute(request: .init(reference: reference), catalog: []).isEmpty)
    }

    func test_match_promoPrefixStoredInCatalogNumerator() {
        let target = card(id: "a", name: "Pikachu", setAbbreviation: "SWSH", numerator: "SWSH262", denominator: "")
        let reference = parser.execute(lines: ["SWSH262"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [target])
        XCTAssertEqual(matches.map(\.card.id), ["a"])
    }

    // MARK: - Precomputed index

    /// The indexed path must propose exactly what the catalog path does,
    /// for every reference shape, reusing one index across recognitions.
    func test_index_matchesCatalogPathForEveryReferenceShape() {
        let catalog = [
            card(id: "a", name: "Charizard ex", setAbbreviation: "OBF", numerator: "125"),
            card(id: "b", name: "Charizard", setAbbreviation: "MEW", numerator: "125"),
            card(id: "c", name: "Pikachu", setAbbreviation: "SVI", numerator: "25", denominator: "198"),
            card(id: "d", name: "Pikachu", setAbbreviation: "SWSH", numerator: "SWSH262", denominator: ""),
            card(id: "e", name: "Raichu", setAbbreviation: "PAL", numerator: "TG12", denominator: "TG30")
        ]
        let index = ScannedCardIndex(catalog: catalog)
        XCTAssertEqual(index.count, catalog.count)
        let references = [
            parser.execute(lines: ["Charizard ex", "OBF 125/197"]),
            parser.execute(lines: ["OBF 125/197"]),
            parser.execute(lines: ["Pikachu", "025/198"]),
            parser.execute(lines: ["Pikachu"]),
            parser.execute(lines: ["Charizard"]),
            parser.execute(lines: ["SWSH262"]),
            parser.execute(lines: ["Raichu", "TG012/TG30"]),
            parser.execute(lines: ["Pikachu", "999/198"]),
            ScannedCardReference()
        ]
        for reference in references {
            let request = ScannedCardMatchRequest(reference: reference)
            XCTAssertEqual(
                matcher.execute(request: request, index: index),
                matcher.execute(request: request, catalog: catalog),
                "Indexed match diverged for \(reference)"
            )
        }
    }

    func test_index_namePrefixRelationshipsBothDirections() {
        let catalog = [
            card(id: "a", name: "Charizard ex", setAbbreviation: "OBF", numerator: "125"),
            card(id: "b", name: "Charizard", setAbbreviation: "MEW", numerator: "6")
        ]
        let index = ScannedCardIndex(catalog: catalog)
        // Scanned name shorter than the printed one.
        let shorter = ScannedCardReference(nameCandidates: ["Charizard"])
        XCTAssertEqual(
            Set(matcher.execute(request: .init(reference: shorter), index: index).map(\.card.id)),
            ["a", "b"]
        )
        // Scanned line longer than the printed name, exact match first.
        let longer = ScannedCardReference(nameCandidates: ["Charizard ex"])
        XCTAssertEqual(
            matcher.execute(request: .init(reference: longer), index: index).map(\.card.id),
            ["a", "b"]
        )
        // A substring inside the name is not name evidence.
        let substring = ScannedCardReference(nameCandidates: ["harizard"])
        XCTAssertTrue(matcher.execute(request: .init(reference: substring), index: index).isEmpty)
    }

    func test_index_duplicateCatalogEntriesKeepFirstInCatalogOrder() {
        let first = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25")
        let duplicate = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25")
        let index = ScannedCardIndex(catalog: [first, duplicate])
        let reference = ScannedCardReference(nameCandidates: ["Pikachu"])
        XCTAssertEqual(
            matcher.execute(request: .init(reference: reference), index: index).map(\.card.id),
            ["a"]
        )
    }

    func test_index_emptyCatalogMatchesNothing() {
        let index = ScannedCardIndex(catalog: [])
        let reference = parser.execute(lines: ["OBF 125/197"])
        XCTAssertTrue(matcher.execute(request: .init(reference: reference), index: index).isEmpty)
        XCTAssertTrue(matcher.substringMatches(for: "chariz", index: index).isEmpty)
    }

    func test_substringMatches_usesFoldedNamesSortedByName() {
        let catalog = [
            card(id: "a", name: "Charizard ex", setAbbreviation: "OBF", numerator: "125"),
            card(id: "b", name: "Charmeleon", setAbbreviation: "MEW", numerator: "5"),
            card(id: "c", name: "Pokémon Breeder", setAbbreviation: "SVI", numerator: "90")
        ]
        let index = ScannedCardIndex(catalog: catalog)
        XCTAssertEqual(
            matcher.substringMatches(for: "char", index: index).map(\.card.id),
            ["a", "b"]
        )
        XCTAssertEqual(
            matcher.substringMatches(for: "pokemon", index: index).map(\.card.id),
            ["c"]
        )
        XCTAssertTrue(matcher.substringMatches(for: "c", index: index).isEmpty)
        XCTAssertEqual(
            matcher.substringMatches(for: "char", index: index, maximumMatches: 1).map(\.card.id),
            ["a"]
        )
    }
}
