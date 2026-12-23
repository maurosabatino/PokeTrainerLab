import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class ScannedCardTests {
    private let parser = ParseScannedCardTextUseCase()
    private let matcher = MatchScannedCardUseCase()

    // MARK: - Parser

    @Test
    func test_parse_setAbbreviationAndCollectorNumber() {
        let reference = parser.execute(lines: ["Charizard ex", "OBF 125/197"])
        #expect((reference.setAbbreviation) == "OBF")
        #expect((reference.collectorNumerator) == "125")
        #expect((reference.collectorDenominator) == "197")
        #expect((reference.nameCandidates) == ["Charizard ex"])
        #expect(reference.hasSetAndNumber)
    }

    @Test
    func test_parse_numberOnlyWithSpacesAndLeadingZeros() {
        let reference = parser.execute(lines: ["Pikachu", "025 / 198"])
        #expect((reference.setAbbreviation) == nil)
        #expect((reference.collectorNumerator) == "025")
        #expect((reference.collectorDenominator) == "198")
    }

    @Test
    func test_parse_trainerGalleryNumber() {
        let reference = parser.execute(lines: ["TG12/TG30"])
        #expect((reference.collectorNumerator) == "TG12")
        #expect((reference.collectorDenominator) == "TG30")
    }

    @Test
    func test_parse_abbreviationOnSeparateLine() {
        let reference = parser.execute(lines: ["Mew ex", "MEW", "151/165"])
        #expect((reference.setAbbreviation) == "MEW")
        #expect((reference.collectorNumerator) == "151")
    }

    @Test
    func test_parse_promoCodeWithoutDenominator() {
        let reference = parser.execute(lines: ["Pikachu", "SWSH262"])
        #expect((reference.setAbbreviation) == "SWSH")
        #expect((reference.collectorNumerator) == "262")
        #expect((reference.collectorDenominator) == nil)
    }

    @Test
    func test_parse_dropsBoilerplateFromNameCandidates() {
        let reference = parser.execute(lines: [
            "Pokémon", "Basic", "Bulbasaur", "HP 70", "Weakness", "Illus. Mitsuhiro Arita"
        ])
        #expect((reference.nameCandidates) == ["Bulbasaur"])
    }

    @Test
    func test_parse_emptyInputIsEmptyReference() {
        #expect(parser.execute(lines: []).isEmpty)
        #expect(parser.execute(lines: ["  ", ""]).isEmpty)
    }

    @Test
    func test_parse_lowercaseSetAbbreviationIsNormalized() {
        let reference = parser.execute(lines: ["Charizard ex", "obf 125/197"])
        #expect((reference.setAbbreviation) == "OBF")
        #expect((reference.collectorNumerator) == "125")
    }

    @Test
    func test_parse_hpTokenIsNotASetAbbreviation() {
        let reference = parser.execute(lines: ["Pikachu", "HP 025/198"])
        #expect((reference.setAbbreviation) == nil)
        #expect((reference.collectorNumerator) == "025")
    }

    @Test
    func test_parse_yearRangeIsNotACollectorCode() {
        let reference = parser.execute(lines: ["Pikachu", "©2023/2024 Nintendo"])
        #expect((reference.collectorNumerator) == nil)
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

    @Test
    func test_match_setAndNumberIsExact() {
        let target = card(id: "a", name: "Charizard ex", setAbbreviation: "OBF", numerator: "125")
        let other = card(id: "b", name: "Charizard ex", setAbbreviation: "MEW", numerator: "125")
        let reference = parser.execute(lines: ["OBF 125/197"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [other, target])
        #expect((matches.map(\.card.id)) == ["a"])
        #expect((matches.first?.confidence) == .setAndNumber)
    }

    @Test
    func test_match_leadingZerosAreNormalized() {
        let target = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25", denominator: "198")
        let reference = parser.execute(lines: ["SVI 025/198"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [target])
        #expect((matches.map(\.card.id)) == ["a"])
        #expect((matches.first?.confidence) == .setAndNumber)
    }

    @Test
    func test_match_numberAndNameDisambiguatesWithoutSet() {
        let target = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25", denominator: "198")
        let other = card(id: "b", name: "Raichu", setAbbreviation: "PAL", numerator: "25", denominator: "193")
        let reference = parser.execute(lines: ["Pikachu", "25/198"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [other, target])
        #expect((matches.map(\.card.id)) == ["a"])
        #expect((matches.first?.confidence) == .numberAndName)
    }

    @Test
    func test_match_nameOnlyProposesEveryPrinting() {
        let first = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25")
        let second = card(id: "b", name: "Pikachu", setAbbreviation: "PAL", numerator: "62")
        let reference = parser.execute(lines: ["Pikachu"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [first, second])
        #expect(Set(matches.map(\.card.id)) == ["a", "b"])
        #expect(matches.allSatisfy { $0.confidence == .nameOnly })
    }

    @Test
    func test_match_wrongNumberRejectsNameOnlyEvidence() {
        let target = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25")
        let reference = parser.execute(lines: ["Pikachu", "999/198"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [target])
        #expect(matches.isEmpty)
    }

    @Test
    func test_match_noCatalogCardReturnsEmpty() {
        let reference = parser.execute(lines: ["OBF 125/197"])
        #expect(matcher.execute(request: .init(reference: reference), catalog: []).isEmpty)
    }

    @Test
    func test_match_promoPrefixStoredInCatalogNumerator() {
        let target = card(id: "a", name: "Pikachu", setAbbreviation: "SWSH", numerator: "SWSH262", denominator: "")
        let reference = parser.execute(lines: ["SWSH262"])
        let matches = matcher.execute(request: .init(reference: reference), catalog: [target])
        #expect((matches.map(\.card.id)) == ["a"])
    }

    // MARK: - Precomputed index

    /// The indexed path must propose exactly what the catalog path does,
    /// for every reference shape, reusing one index across recognitions.
    @Test
    func test_index_matchesCatalogPathForEveryReferenceShape() {
        let catalog = [
            card(id: "a", name: "Charizard ex", setAbbreviation: "OBF", numerator: "125"),
            card(id: "b", name: "Charizard", setAbbreviation: "MEW", numerator: "125"),
            card(id: "c", name: "Pikachu", setAbbreviation: "SVI", numerator: "25", denominator: "198"),
            card(id: "d", name: "Pikachu", setAbbreviation: "SWSH", numerator: "SWSH262", denominator: ""),
            card(id: "e", name: "Raichu", setAbbreviation: "PAL", numerator: "TG12", denominator: "TG30")
        ]
        let index = ScannedCardIndex(catalog: catalog)
        #expect((index.count) == (catalog.count))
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
            #expect((matcher.execute(request: request, index: index)) == (matcher.execute(request: request, catalog: catalog)), Comment(rawValue: "Indexed match diverged for \(reference)"))
        }
    }

    @Test
    func test_index_namePrefixRelationshipsBothDirections() {
        let catalog = [
            card(id: "a", name: "Charizard ex", setAbbreviation: "OBF", numerator: "125"),
            card(id: "b", name: "Charizard", setAbbreviation: "MEW", numerator: "6")
        ]
        let index = ScannedCardIndex(catalog: catalog)
        // Scanned name shorter than the printed one.
        let shorter = ScannedCardReference(nameCandidates: ["Charizard"])
        #expect(Set(matcher.execute(request: .init(reference: shorter), index: index).map(\.card.id)) == ["a", "b"])
        // Scanned line longer than the printed name, exact match first.
        let longer = ScannedCardReference(nameCandidates: ["Charizard ex"])
        #expect((matcher.execute(request: .init(reference: longer), index: index).map(\.card.id)) == ["a", "b"])
        // A substring inside the name is not name evidence.
        let substring = ScannedCardReference(nameCandidates: ["harizard"])
        #expect(matcher.execute(request: .init(reference: substring), index: index).isEmpty)
    }

    @Test
    func test_index_duplicateCatalogEntriesKeepFirstInCatalogOrder() {
        let first = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25")
        let duplicate = card(id: "a", name: "Pikachu", setAbbreviation: "SVI", numerator: "25")
        let index = ScannedCardIndex(catalog: [first, duplicate])
        let reference = ScannedCardReference(nameCandidates: ["Pikachu"])
        #expect((matcher.execute(request: .init(reference: reference), index: index).map(\.card.id)) == ["a"])
    }

    @Test
    func test_index_emptyCatalogMatchesNothing() {
        let index = ScannedCardIndex(catalog: [])
        let reference = parser.execute(lines: ["OBF 125/197"])
        #expect(matcher.execute(request: .init(reference: reference), index: index).isEmpty)
        #expect(matcher.substringMatches(for: "chariz", index: index).isEmpty)
    }

    @Test
    func test_substringMatches_usesFoldedNamesSortedByName() {
        let catalog = [
            card(id: "a", name: "Charizard ex", setAbbreviation: "OBF", numerator: "125"),
            card(id: "b", name: "Charmeleon", setAbbreviation: "MEW", numerator: "5"),
            card(id: "c", name: "Pokémon Breeder", setAbbreviation: "SVI", numerator: "90")
        ]
        let index = ScannedCardIndex(catalog: catalog)
        #expect((matcher.substringMatches(for: "char", index: index).map(\.card.id)) == ["a", "b"])
        #expect((matcher.substringMatches(for: "pokemon", index: index).map(\.card.id)) == ["c"])
        #expect(matcher.substringMatches(for: "c", index: index).isEmpty)
        #expect((matcher.substringMatches(for: "char", index: index, maximumMatches: 1).map(\.card.id)) == ["a"])
    }
}
