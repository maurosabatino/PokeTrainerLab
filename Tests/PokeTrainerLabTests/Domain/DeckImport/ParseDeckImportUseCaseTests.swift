import XCTest
@testable import PokeTrainerLab

final class ParseDeckImportUseCaseTests: XCTestCase {
    func test_execute_parsesLimitlessEnglishDecklist() {
        let sut = ParseDeckImportUseCase()

        let input = """
        Pokémon: 2
        1 Meowth ex POR 62
        1 Dusknoir SFA 20

        Trainer: 3
        2 Rare Candy SVI 256
        1 Rare Candy MEG 175

        Energy: 1
        1 Neo Upper Energy TEF 162
        """

        let result = sut.execute(text: input)

        XCTAssertEqual(result.ignoredLines, [])
        XCTAssertEqual(result.lines.count, 5)

        XCTAssertEqual(result.lines[0].quantity, 1)
        XCTAssertEqual(result.lines[0].name, "Meowth ex")
        XCTAssertEqual(result.lines[0].setCode, "POR")
        XCTAssertEqual(result.lines[0].collectorNumber, "62")
        XCTAssertEqual(result.lines[0].section, .pokemon)

        XCTAssertEqual(result.lines[2].quantity, 2)
        XCTAssertEqual(result.lines[2].name, "Rare Candy")
        XCTAssertEqual(result.lines[2].setCode, "SVI")
        XCTAssertEqual(result.lines[2].collectorNumber, "256")
        XCTAssertEqual(result.lines[2].section, .trainer)

        XCTAssertEqual(result.lines[4].quantity, 1)
        XCTAssertEqual(result.lines[4].name, "Neo Upper Energy")
        XCTAssertEqual(result.lines[4].setCode, "TEF")
        XCTAssertEqual(result.lines[4].collectorNumber, "162")
        XCTAssertEqual(result.lines[4].section, .energy)
    }

    func test_execute_parsesItalianSectionNames() {
        let sut = ParseDeckImportUseCase()

        let input = """
        Pokémon: 1
        1 Meowth ex POR 62

        Allenatore: 1
        1 Determinazione di Lylia MEG 119

        Energia: 1
        1 Energia Psico MEE 5
        """

        let result = sut.execute(text: input)

        XCTAssertEqual(result.ignoredLines, [])
        XCTAssertEqual(result.lines.map(\.section), [.pokemon, .trainer, .energy])
    }

    // TCG Live IT exports "Carte Allenatore:" instead of "Allenatore:".
    func test_execute_parsesTCGLiveItalianTrainerSection() {
        let sut = ParseDeckImportUseCase()

        let input = """
        Pokémon: 1
        1 Meowth ex POR 62

        Carte Allenatore: 2
        2 Determinazione di Lylia MEG 119

        Energia: 1
        1 Energia Psico MEE 5
        """

        let result = sut.execute(text: input)

        XCTAssertEqual(result.ignoredLines, [])
        XCTAssertEqual(result.lines.count, 3)
        XCTAssertEqual(result.lines.map(\.section), [.pokemon, .trainer, .energy])
        XCTAssertEqual(result.lines[1].name, "Determinazione di Lylia")
        XCTAssertEqual(result.lines[1].setCode, "MEG")
        XCTAssertEqual(result.lines[1].quantity, 2)
    }

    // TCG Live appends "Total Cards: 60" (EN) / "Totale carte: 60" (IT) at the end.
    func test_execute_ignoresFooterLines() {
        let sut = ParseDeckImportUseCase()

        let inputEN = """
        Pokémon: 1
        1 Meowth ex POR 62

        Trainer: 1
        1 Ultra Ball MEG 131

        Energy: 1
        1 Fire Energy MEE 2

        Total Cards: 60
        """

        let inputIT = """
        Pokémon: 1
        1 Meowth ex POR 62

        Carte Allenatore: 1
        1 Ultra Ball MEG 131

        Energia: 1
        1 Energia Fuoco MEE 2

        Totale carte: 60
        """

        let resultEN = sut.execute(text: inputEN)
        let resultIT = sut.execute(text: inputIT)

        XCTAssertEqual(resultEN.ignoredLines, [])
        XCTAssertEqual(resultEN.lines.count, 3)

        XCTAssertEqual(resultIT.ignoredLines, [])
        XCTAssertEqual(resultIT.lines.count, 3)
    }

    // Promo set codes with a hyphen (PR-SV) must be preserved intact.
    func test_execute_parsesPromoSetCodeWithHyphen() {
        let sut = ParseDeckImportUseCase()

        let input = """
        Pokémon: 1
        2 Team Rocket's Mewtwo ex PR-SV 216
        """

        let result = sut.execute(text: input)

        XCTAssertEqual(result.ignoredLines, [])
        XCTAssertEqual(result.lines.count, 1)
        XCTAssertEqual(result.lines[0].setCode, "PR-SV")
        XCTAssertEqual(result.lines[0].collectorNumber, "216")
        XCTAssertEqual(result.lines[0].name, "Team Rocket's Mewtwo ex")
        XCTAssertEqual(result.lines[0].quantity, 2)
    }

    // Energy names include the type in curly braces: "Basic {R} Energy".
    func test_execute_parsesEnergyNameWithCurlyBraces() {
        let sut = ParseDeckImportUseCase()

        let input = """
        Energy: 3
        3 Basic {R} Energy OBF 230
        2 Basic {D} Energy BUS 168
        3 Basic {P} Energy MEW 207
        """

        let result = sut.execute(text: input)

        XCTAssertEqual(result.ignoredLines, [])
        XCTAssertEqual(result.lines.count, 3)
        XCTAssertEqual(result.lines[0].name, "Basic {R} Energy")
        XCTAssertEqual(result.lines[1].name, "Basic {D} Energy")
        XCTAssertEqual(result.lines[2].name, "Basic {P} Energy")
        XCTAssertEqual(result.lines[0].section, .energy)
    }

    func test_execute_parsesFullItalianDecklistWithSectionCounts() {
        let sut = ParseDeckImportUseCase()

        let input = """
        Pokémon: 23
        4 Dreepy TWM 128
        4 Drakloak TWM 129
        2 Dragapult-ex TWM 130
        2 Torchic DRI 40
        1 Combusken DRI 41
        2 Blaziken-ex JTG 24
        2 Budew ASC 16
        2 Munkidori TWM 95
        1 Clefairy-ex di Lylia JTG 56
        1 Fezandipiti-ex ASC 142
        1 Chi-Yu TWM 39
        1 Meowth-ex POR 62

        Allenatore: 29
        4 Determinazione di Lylia MEG 119
        3 Ordini del Capo MEG 114
        2 Piros SCR 133
        1 Lucinda PFL 87
        4 Poffin del Cuore TEF 144
        4 Ultra Ball MEG 131
        3 Poké Pad POR 81
        2 Barella Notturna ASC 196
        2 Caramella rara MEG 125
        1 Timbro Ingiusto TWM 165
        1 Cartelrosso Speciale CRI 82
        1 Rovine Insidiose MEG 127
        1 Torre di Guardia del Team Rocket DRI 180

        Energia: 8
        3 Energia Fuoco MEE 2
        3 Energia Psico MEE 5
        2 Energia Oscurità MEE 7
        """

        let result = sut.execute(text: input)

        XCTAssertEqual(result.ignoredLines, [])
        XCTAssertEqual(result.lines.count, 28)

        let pokemonLines = result.lines.filter { $0.section == .pokemon }
        let trainerLines = result.lines.filter { $0.section == .trainer }
        let energyLines = result.lines.filter { $0.section == .energy }

        XCTAssertEqual(pokemonLines.count, 12)
        XCTAssertEqual(trainerLines.count, 13)
        XCTAssertEqual(energyLines.count, 3)

        // Multi-word name with Italian characters
        let clefairy = pokemonLines.first { $0.name == "Clefairy-ex di Lylia" }
        XCTAssertNotNil(clefairy)
        XCTAssertEqual(clefairy?.setCode, "JTG")
        XCTAssertEqual(clefairy?.collectorNumber, "56")
        XCTAssertEqual(clefairy?.quantity, 1)

        // Multi-word trainer name
        let tower = trainerLines.first { $0.name == "Torre di Guardia del Team Rocket" }
        XCTAssertNotNil(tower)
        XCTAssertEqual(tower?.setCode, "DRI")
        XCTAssertEqual(tower?.collectorNumber, "180")

        // Energy with single-digit collector number
        let fireEnergy = energyLines.first { $0.name == "Energia Fuoco" }
        XCTAssertNotNil(fireEnergy)
        XCTAssertEqual(fireEnergy?.setCode, "MEE")
        XCTAssertEqual(fireEnergy?.collectorNumber, "2")
        XCTAssertEqual(fireEnergy?.quantity, 3)
    }

    func test_execute_keepsUnparseableLinesAsIgnored() {
        let sut = ParseDeckImportUseCase()

        let input = """
        Pokémon: 1
        not a valid card row
        1 Meowth ex POR 62
        """

        let result = sut.execute(text: input)

        XCTAssertEqual(result.lines.count, 1)
        XCTAssertEqual(result.ignoredLines, ["not a valid card row"])
    }
}
