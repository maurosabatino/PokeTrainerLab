import XCTest
@testable import PokeTrainerLabDomain

final class BuildOfficialDeckListUseCaseTests: XCTestCase {
    private let useCase = BuildOfficialDeckListUseCase()

    // MARK: - Builder rows

    func test_buildsFormSectionsFromCatalog() {
        let document = useCase.execute(input(deck: sampleDeck().deck, cards: sampleDeck().cards))

        XCTAssertEqual(document.format, .standard)
        XCTAssertEqual(document.playerName, "Mauro Sabatino")
        XCTAssertEqual(document.playerID, "1234567")
        XCTAssertEqual(document.dateOfBirthText, "03/14/1990")
        XCTAssertEqual(document.ageDivision, .masters)
        XCTAssertEqual(document.pokemonRows, [
            OfficialDeckListPokemonRow(
                quantity: 4, name: "Dreepy", setAbbreviation: "TWM",
                collectorNumber: "128", regulationMark: "H"
            )
        ])
        XCTAssertEqual(document.trainerRows, [
            OfficialDeckListNameRow(quantity: 4, name: "Iono")
        ])
        XCTAssertEqual(document.energyRows, [
            OfficialDeckListNameRow(quantity: 8, name: "Basic Psychic Energy")
        ])
        XCTAssertEqual(document.pokemonTotal, 4)
        XCTAssertEqual(document.trainerTotal, 4)
        XCTAssertEqual(document.energyTotal, 8)
        XCTAssertEqual(document.totalCards, 16)
        XCTAssertTrue(document.hasTotalWarning)
        XCTAssertTrue(document.missingFields.isEmpty)
        XCTAssertTrue(document.unresolvedRows.isEmpty)
        XCTAssertEqual(document.missingRegulationMarkCount, 0)
    }

    func test_sixtyCards_hasNoTotalWarning() {
        var deck = sampleDeck().deck
        deck.cards.append(DeckCard(
            variantID: "energy", functionalCardID: "fn", deckLimitID: "dl-energy",
            section: .energy, quantity: 44
        ))
        let document = useCase.execute(input(deck: deck, cards: sampleDeck().cards))
        XCTAssertEqual(document.totalCards, 60)
        XCTAssertFalse(document.hasTotalWarning)
        // Same printing entered twice aggregates into one form row.
        XCTAssertEqual(document.energyRows.first?.quantity, 52)
    }

    func test_unresolvedCardsAndImportLines_areDeclaredNotCounted() {
        var deck = sampleDeck().deck
        deck.cards.append(DeckCard(
            variantID: "ghost-id", functionalCardID: "fn", deckLimitID: "dl-ghost",
            section: .pokemon, quantity: 2
        ))
        deck.unresolvedImportLines = [
            DeckImportLine(
                quantity: 3, name: "Mystery Card", setCode: "XYZ",
                collectorNumber: "9", section: .trainer
            )
        ]
        let document = useCase.execute(input(deck: deck, cards: sampleDeck().cards))
        XCTAssertEqual(document.unresolvedTotal, 5)
        XCTAssertEqual(
            Set(document.unresolvedRows.map(\.label)),
            ["ghost-id", "Mystery Card XYZ 9"]
        )
        XCTAssertEqual(document.totalCards, 16)
        XCTAssertTrue(document.hasWarnings)
    }

    func test_missingRegulationMark_isCountedAndBlank() {
        let card = TestCardFactory.make(.init(
            id: "old", name: "Oldmon", regulationMark: nil
        ))
        let deck = Deck(name: "X", cards: [
            DeckCard(
                variantID: "old", functionalCardID: "fn", deckLimitID: "dl",
                section: .pokemon, quantity: 1
            )
        ])
        let document = useCase.execute(input(deck: deck, cards: ["old": card]))
        XCTAssertNil(document.pokemonRows.first?.regulationMark)
        XCTAssertEqual(document.missingRegulationMarkCount, 1)
    }

    func test_emptyProfile_declaresEveryMissingField() {
        let document = useCase.execute(input(
            deck: sampleDeck().deck, cards: sampleDeck().cards,
            profile: .default
        ))
        XCTAssertEqual(
            document.missingFields,
            [.playerName, .playerID, .dateOfBirth, .ageDivision]
        )
        XCTAssertEqual(document.dateOfBirthText, "")
        XCTAssertNil(document.ageDivision)
    }

    func test_displayNameFallbackAndDivisionOverride() {
        var profile = UserProfile.default
        profile.displayName = "Mauro"
        profile.ageDivisionOverride = .senior
        let document = useCase.execute(input(
            deck: sampleDeck().deck, cards: sampleDeck().cards, profile: profile
        ))
        XCTAssertEqual(document.playerName, "Mauro")
        XCTAssertEqual(document.ageDivision, .senior)
        XCTAssertFalse(document.missingFields.contains(.playerName))
        XCTAssertFalse(document.missingFields.contains(.ageDivision))
        // The form still wants the date of birth itself.
        XCTAssertTrue(document.missingFields.contains(.dateOfBirth))
    }

    func test_expandedFormatAndUnlimitedMapping() {
        let document = useCase.execute(input(
            deck: sampleDeck().deck, cards: sampleDeck().cards, format: .expanded
        ))
        XCTAssertEqual(document.format, .expanded)
        XCTAssertNil(OfficialDeckListFormat(deckFormat: .unlimited))
        var profile = UserProfile.default
        profile.competitiveFormat = .unlimited
        XCTAssertEqual(OfficialDeckListFormat.default(profile: profile), .standard)
        profile.competitiveFormat = .expanded
        XCTAssertEqual(OfficialDeckListFormat.default(profile: profile), .expanded)
    }

    // MARK: - Age division (season-derived, no hard-coded years)

    func test_division_boundariesWithinASeason() {
        // Season ending 2026 (reference in spring 2026): turning 11 in
        // 2026 is Junior, 12–15 Senior, 16 Masters.
        let spring = date(year: 2026, month: 3, day: 1)
        XCTAssertEqual(PlayAgeDivision.computed(birthYear: 2015, on: spring), .junior)
        XCTAssertEqual(PlayAgeDivision.computed(birthYear: 2014, on: spring), .senior)
        XCTAssertEqual(PlayAgeDivision.computed(birthYear: 2011, on: spring), .senior)
        XCTAssertEqual(PlayAgeDivision.computed(birthYear: 2010, on: spring), .masters)
    }

    func test_division_rollsOverWithTheSeasonInSeptember() {
        // Same birth year, one day apart across the season boundary:
        // August 2026 is still the 2025–26 season (Senior), September
        // 2026 starts 2026–27 (Masters).
        XCTAssertEqual(
            PlayAgeDivision.computed(birthYear: 2011, on: date(year: 2026, month: 8, day: 31)),
            .senior
        )
        XCTAssertEqual(
            PlayAgeDivision.computed(birthYear: 2011, on: date(year: 2026, month: 9, day: 1)),
            .masters
        )
        // And a decade later the same rule still applies unchanged.
        XCTAssertEqual(
            PlayAgeDivision.computed(birthYear: 2025, on: date(year: 2036, month: 3, day: 1)),
            .junior
        )
        XCTAssertEqual(
            PlayAgeDivision.computed(birthYear: 2020, on: date(year: 2036, month: 3, day: 1)),
            .masters
        )
    }

    // MARK: - Profile persistence compatibility

    func test_profile_decodesLegacyJSONWithoutPlayFields() throws {
        let json = """
        {"displayName":"Mauro","cardLanguage":{"identifier":"it-IT"},\
        "appLanguage":"it","competitiveFormat":"expanded"}
        """
        let profile = try JSONDecoder().decode(UserProfile.self, from: Data(json.utf8))
        XCTAssertEqual(profile.displayName, "Mauro")
        XCTAssertEqual(profile.firstName, "")
        XCTAssertEqual(profile.lastName, "")
        XCTAssertEqual(profile.playerID, "")
        XCTAssertNil(profile.dateOfBirth)
        XCTAssertNil(profile.ageDivisionOverride)
        XCTAssertEqual(profile.playerName, "Mauro")
    }

    func test_profile_roundTripsPlayFields() throws {
        var profile = UserProfile.default
        profile.firstName = "Mauro"
        profile.lastName = "Sabatino"
        profile.playerID = "1234567"
        profile.dateOfBirth = PlayerBirthDate(year: 1990, month: 3, day: 14)
        profile.ageDivisionOverride = .masters
        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(UserProfile.self, from: data)
        XCTAssertEqual(decoded, profile)
    }

    func test_birthDate_formatsAndValidates() {
        XCTAssertEqual(
            PlayerBirthDate(year: 2001, month: 1, day: 5).formattedForOfficialForm,
            "01/05/2001"
        )
        XCTAssertTrue(PlayerBirthDate(year: 2000, month: 2, day: 29).isValid)
        XCTAssertFalse(PlayerBirthDate(year: 2001, month: 2, day: 29).isValid)
        XCTAssertFalse(PlayerBirthDate(year: 2001, month: 13, day: 1).isValid)
    }

    // MARK: - Fixtures

    private func input(
        deck: Deck,
        cards: [String: PokemonCard],
        profile: UserProfile? = nil,
        format: OfficialDeckListFormat = .standard
    ) -> BuildOfficialDeckListUseCase.Input {
        BuildOfficialDeckListUseCase.Input(
            deck: deck,
            cardsByVariantID: cards,
            profile: profile ?? fullProfile(),
            format: format,
            referenceDate: date(year: 2026, month: 3, day: 1)
        )
    }

    private func fullProfile() -> UserProfile {
        var profile = UserProfile.default
        profile.firstName = "Mauro"
        profile.lastName = "Sabatino"
        profile.playerID = "1234567"
        profile.dateOfBirth = PlayerBirthDate(year: 1990, month: 3, day: 14)
        return profile
    }

    private func sampleDeck() -> (deck: Deck, cards: [String: PokemonCard]) {
        let dreepy = TestCardFactory.make(.init(
            id: "sv06-128", name: "Dreepy", setCode: "sv06", setAbbreviation: "TWM",
            collectorNumberFull: "128/167", collectorNumberNumerator: "128",
            regulationMark: "H"
        ))
        let iono = TestCardFactory.make(.init(
            id: "sv02-185", name: "Iono", cardType: .trainer, setCode: "sv02",
            setAbbreviation: "PAL", collectorNumberFull: "185/193",
            collectorNumberNumerator: "185", trainerSubtype: .supporter
        ))
        let energy = TestCardFactory.make(.init(
            id: "energy", name: "Basic Psychic Energy", cardType: .energy,
            setCode: "sve", setAbbreviation: "SVE",
            collectorNumberFull: "5", collectorNumberNumerator: "5",
            regulationMark: nil, energyKind: .basic
        ))
        let deck = Deck(name: "Dragapult", cards: [
            DeckCard(
                variantID: dreepy.id, functionalCardID: "fn1",
                deckLimitID: "dl1", section: .pokemon, quantity: 4
            ),
            DeckCard(
                variantID: iono.id, functionalCardID: "fn2",
                deckLimitID: "dl2", section: .trainer, quantity: 4
            ),
            DeckCard(
                variantID: energy.id, functionalCardID: "fn3",
                deckLimitID: "dl3", section: .energy, quantity: 8
            )
        ])
        return (deck, [dreepy.id: dreepy, iono.id: iono, energy.id: energy])
    }

    private func date(year: Int, month: Int, day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        // Test fixture dates are always valid calendar dates.
        return Calendar.current.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }
}
