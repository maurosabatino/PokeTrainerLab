import Foundation
import Testing
@testable import PokeTrainerLabDomain

/// Realistic 60-card fixtures in the three text flavours, plus the
/// CSV/JSON standalone files. Round-trips must preserve every card,
/// including unresolved/unknown rows.
@Suite(.serialized)
final class DeckFormatsRoundTripTests {
    private let parser = ParseDeckImportUseCase()

    // MARK: - Fixtures (Dragapult ex, 18 / 34 / 8 = 60)

    private let ptcglFixture = """
    Pokémon: 18
    4 Dreepy TWM 128
    4 Drakloak TWM 129
    3 Dragapult ex TWM 130
    2 Duskull SFA 18
    2 Dusclops SFA 19
    1 Dusknoir SFA 20
    1 Fezandipiti ex SFA 38
    1 Budew PRE 4

    Trainer: 34
    4 Arven OBF 186
    3 Iono PAL 185
    2 Boss's Orders PAL 172
    4 Ultra Ball SVI 196
    4 Nest Ball SVI 181
    3 Rare Candy SVI 191
    2 Buddy-Buddy Poffin TEF 144
    2 Night Stretcher SFA 61
    2 Counter Catcher PAR 160
    2 Artazon PAL 171
    2 Technical Machine: Evolution PAR 178
    1 Unfair Stamp TWM 165
    1 Super Rod PAL 188
    1 Switch SVI 194
    1 Earthen Vessel PAR 163

    Energy: 8
    4 Basic Psychic Energy SVE 5
    4 Basic Fire Energy SVE 2

    Total Cards: 60
    """

    private let limitlessFixture = """
    Pokémon (18)
    - 4x Dreepy (TWM) 128
    - 4 Drakloak TWM 129
    * 3 Dragapult ex [TWM 130]
    2 Duskull SFA 18
    2 Dusclops SFA 19
    1 Dusknoir SFA 20
    1 Fezandipiti ex SFA 38
    1 Budew PRE 4
    Trainer - 34
    4 Arven OBF 186
    3 Iono PAL 185
    2 Boss's Orders PAL 172
    4 Ultra Ball SVI 196
    4 Nest Ball SVI 181
    3 Rare Candy SVI 191
    2 Buddy-Buddy Poffin TEF 144
    2 Night Stretcher SFA 61
    2 Counter Catcher PAR 160
    2 Artazon PAL 171
    2 Technical Machine: Evolution PAR 178
    1 Unfair Stamp TWM 165
    1 Super Rod PAL 188
    1 Switch SVI 194
    1 Earthen Vessel PAR 163
    Energy (8)
    4 Basic Psychic Energy
    4 Fire Energy
    """

    private let italianFixture = """
    Pokémon: 18
    4 Dreepy TWM 128
    4 Drakloak TWM 129
    3 Dragapult ex TWM 130
    2 Duskull SFA 18
    2 Dusclops SFA 19
    1 Dusknoir SFA 20
    1 Fezandipiti ex SFA 38
    1 Budew PRE 4
    Carte Allenatore: 34
    4 Arven OBF 186
    3 Iono PAL 185
    2 Boss's Orders PAL 172
    4 Ultra Ball SVI 196
    4 Nest Ball SVI 181
    3 Rare Candy SVI 191
    2 Buddy-Buddy Poffin TEF 144
    2 Night Stretcher SFA 61
    2 Counter Catcher PAR 160
    2 Artazon PAL 171
    2 Technical Machine: Evolution PAR 178
    1 Unfair Stamp TWM 165
    1 Super Rod PAL 188
    1 Switch SVI 194
    1 Earthen Vessel PAR 163
    Energia: 8
    4 Energia Psico
    4 Energia Fuoco
    Totale carte: 60
    """

    @Test
    func test_ptcglFixture_parses60WithNoLoss() {
        let result = parser.execute(text: ptcglFixture)
        #expect((result.totalCards) == 60)
        #expect(result.ignoredLines.isEmpty, Comment(rawValue: "\(result.ignoredLines)"))
        #expect(result.warnings.isEmpty, Comment(rawValue: "\(result.warnings)"))
        #expect(result.unknownLines.isEmpty)
    }

    @Test
    func test_limitlessFixture_parses60WithNoLoss() {
        let result = parser.execute(text: limitlessFixture)
        #expect((result.totalCards) == 60)
        #expect(result.ignoredLines.isEmpty, Comment(rawValue: "\(result.ignoredLines)"))
        #expect(result.warnings.isEmpty, Comment(rawValue: "\(result.warnings)"))
        // Name-only basic Energy maps to the canonical SVE printing.
        let energy = result.lines.filter { $0.section == .energy }
        #expect(Set(energy.map { "\($0.setCode) \($0.collectorNumber)" }) == ["SVE 5", "SVE 2"])
    }

    @Test
    func test_italianFixture_parses60WithNoLoss() {
        let result = parser.execute(text: italianFixture)
        #expect((result.totalCards) == 60)
        #expect(result.ignoredLines.isEmpty, Comment(rawValue: "\(result.ignoredLines)"))
        #expect(result.warnings.isEmpty, Comment(rawValue: "\(result.warnings)"))
        let energy = result.lines.filter { $0.section == .energy }
        #expect(Set(energy.map { "\($0.setCode) \($0.collectorNumber)" }) == ["SVE 5", "SVE 2"])
    }

    @Test
    func test_textRoundTrip_ptcglAndLimitless_preserveEveryLine() {
        for fixture in [ptcglFixture, limitlessFixture] {
            let parsed = parser.execute(text: fixture)
            let (deck, cards) = deckAndCards(from: parsed.lines)
            for format in [DeckExportFormat.ptcgl, .limitless] {
                let exported = ExportDeckUseCase().execute(
                    deck: deck, cardsByVariantID: cards, format: format
                )
                let reparsed = parser.execute(text: exported)
                #expect((reparsed.totalCards) == 60, Comment(rawValue: exported))
                #expect(reparsed.ignoredLines.isEmpty, Comment(rawValue: exported))
                #expect(Set(reparsed.lines.map(lineKey)) == Set(parsed.lines.map(lineKey)), Comment(rawValue: exported))
            }
        }
    }

    @Test
    func test_csvAndJSONRoundTrip_preserveDeckIncludingUnresolvedAndUnknown() throws {
        let parsed = parser.execute(text: ptcglFixture)
        let (parsedDeck, cards) = deckAndCards(from: parsed.lines)
        var deck = parsedDeck
        deck.unresolvedImportLines = [
            DeckImportLine(quantity: 2, name: "Future Card", setCode: "XYZ",
                           collectorNumber: "1", section: .trainer)
        ]
        deck.cards.append(DeckCard(
            variantID: "ghost-id", functionalCardID: "fn", deckLimitID: "dl",
            section: .unknown, quantity: 1
        ))

        let csv = ExportDeckCSVUseCase().execute(deck: deck, cardsByVariantID: cards)
        #expect(csv.contains("unresolved"), Comment(rawValue: csv))
        #expect(csv.contains("unknown"), Comment(rawValue: csv))
        let csvImport = try ParseDeckFileUseCase().execute(text: csv)
        #expect((csvImport.result.totalCards) == 63)
        #expect(csvImport.result.ignoredLines.isEmpty, Comment(rawValue: "\(csvImport.result.ignoredLines)"))
        #expect(csvImport.result.lines.contains { $0.name == "Future Card" })
        #expect(csvImport.result.lines.contains { $0.name == "ghost-id" })

        let json = try ExportDeckJSONUseCase().executeText(deck: deck, cardsByVariantID: cards)
        let jsonImport = try ParseDeckFileUseCase().execute(text: json)
        #expect((jsonImport.suggestedName) == (deck.name))
        #expect((jsonImport.result.totalCards) == 63)
        #expect(Set(jsonImport.result.lines.map(lineKey)) == Set(csvImport.result.lines.map(lineKey)))
    }

    @Test
    func test_textExport_declaresUnresolvedAndUnknownSection() {
        let deck = Deck(
            name: "X",
            cards: [DeckCard(variantID: "ghost-id", functionalCardID: "fn",
                             deckLimitID: "dl", section: .unknown, quantity: 2)],
            unresolvedImportLines: [
                DeckImportLine(quantity: 1, name: "Future Card", setCode: "XYZ",
                               collectorNumber: "1", section: .trainer)
            ]
        )
        let text = ExportDeckUseCase().execute(deck: deck, cardsByVariantID: [:])
        #expect(text.contains("Unresolved / Unknown: 3"), Comment(rawValue: text))
        #expect(text.contains("1 Future Card XYZ 1"), Comment(rawValue: text))
        #expect(text.contains("2 ghost-id"), Comment(rawValue: text))
        #expect(text.hasSuffix("Total Cards: 3"), Comment(rawValue: text))
        let reparsed = parser.execute(text: text)
        #expect((reparsed.totalCards) == 3)
        #expect((reparsed.unknownLines.count) == 2)
        #expect(reparsed.ignoredLines.isEmpty, Comment(rawValue: "\(reparsed.ignoredLines)"))
    }

    // MARK: - Parser robustness

    @Test
    func test_parser_noiseAndVariants() {
        let text = "\u{FEFF}Pokémon:\t2\n"
            + "• 4x\u{00A0}Dreepy\t(TWM)\u{202F}128\n"
            + "x2 Dreepy TWM 128\n"
            + "Dresseur: 1\n"
            + "- 4 Iono [PAL 185]\n"
            + "Energie: 1\n"
            + "4 Énergie Plante\n"
            + "not a card line\n"
            + "Total de cartes: 99"
        let result = parser.execute(text: text)
        // Duplicates merge: 4 + 2 Dreepy.
        #expect((result.lines.first { $0.name == "Dreepy" }?.quantity) == 6)
        #expect((result.lines.first { $0.name == "Iono" }?.section) == .trainer)
        #expect((result.lines.first { $0.section == .energy }?.setCode) == "SVE")
        #expect((result.ignoredLines) == ["not a card line"])
        #expect(result.warnings.contains(.totalCountMismatch(declared: 99, actual: 14)))
        #expect(result.warnings.contains(
            .sectionCountMismatch(section: .pokemon, declared: 2, actual: 6)
        ))
    }

    @Test
    func test_parser_headerLanguages() {
        let cases: [(String, DeckSection)] = [
            ("Trainer: 1\n4 Iono PAL 185", .trainer),
            ("Carte Allenatore: 1\n4 Iono PAL 185", .trainer),
            ("Cartes Dresseur: 1\n4 Iono PAL 185", .trainer),
            ("Trainerkarten: 1\n4 Iono PAL 185", .trainer),
            ("Cartas de Entrenador: 1\n4 Iono PAL 185", .trainer),
            ("Cartas de Treinador: 1\n4 Iono PAL 185", .trainer),
            ("Energiekarten: 1\n4 Basis Feuerenergie", .energy),
            ("Cartas de Energía: 1\n4 Energía Fuego", .energy),
            ("Cartas de Energia: 1\n4 Energia de Fogo", .energy)
        ]
        for (text, section) in cases {
            let result = parser.execute(text: text)
            #expect((result.lines.first?.section) == section, Comment(rawValue: text))
            #expect(result.ignoredLines.isEmpty, Comment(rawValue: text))
        }
    }

    @Test
    func test_parser_unknownAndNameOnlySpecialEnergyAreKept() {
        let result = parser.execute(text: "4 Dreepy TWM 128\n2 Double Turbo Energy")
        #expect((result.lines.count) == 2)
        #expect((result.unknownLines.map(\.name)) == ["Dreepy"])
        let energy = result.lines.last
        #expect((energy?.section) == .energy)
        #expect((energy?.hasPrintingReference) == false)
        #expect(result.ignoredLines.isEmpty)
    }

    // MARK: - Resolution and build

    @Test
    func test_resolution_normalisesLeadingZerosAndPromoAliases() async throws {
        let promo = TestCardFactory.make(.init(
            id: "svp-001", name: "Pikachu", setCode: "svp", setAbbreviation: "SVP",
            collectorNumberFull: "001", collectorNumberNumerator: "001"
        ))
        let tg = TestCardFactory.make(.init(
            id: "brs-tg01", name: "Flareon", setCode: "brs", setAbbreviation: "BRS",
            collectorNumberFull: "TG01", collectorNumberNumerator: "TG01"
        ))
        let repository = InMemoryCardRepository(cards: [promo, tg])
        let lines = [
            DeckImportLine(quantity: 1, name: "Pikachu", setCode: "PR-SV",
                           collectorNumber: "1", section: .unknown),
            DeckImportLine(quantity: 1, name: "Flareon", setCode: "BRS",
                           collectorNumber: "TG1", section: .pokemon)
        ]
        let result = try await ResolveDeckImportLinesUseCase().execute(
            lines: lines, repository: repository, language: .english
        )
        #expect((result.resolvedLines.count) == 2, Comment(rawValue: "\(result.issues)"))
    }

    @Test
    func test_build_sectionComesFromCardTypeAndDuplicatesMerge() {
        let iono = TestCardFactory.make(.init(
            id: "t1", name: "Iono", cardType: .trainer, setAbbreviation: "PAL",
            collectorNumberFull: "185", collectorNumberNumerator: "185",
            trainerSubtype: .supporter
        ))
        let line = DeckImportLine(quantity: 2, name: "Iono", setCode: "PAL",
                                  collectorNumber: "185", section: .pokemon)
        let deck = BuildDeckFromResolvedImportUseCase().execute(
            name: "X",
            resolvedLines: [
                DeckResolvedImportLine(importLine: line, card: iono),
                DeckResolvedImportLine(importLine: line, card: iono)
            ]
        )
        #expect((deck.cards.count) == 1)
        #expect((deck.cards.first?.section) == .trainer)
        #expect((deck.cards.first?.quantity) == 4)
    }

    // MARK: - File validation

    @Test
    func test_jsonImport_rejectsInvalidDocuments() {
        let useCase = ParseDeckFileUseCase()
        #expect(throws: (any Error).self) { _ = try useCase.execute(text: #"{"cards": [{"quantity": true, "name": "X"}]}"#) }
        #expect(throws: (any Error).self) { _ = try useCase.execute(text: #"{"schemaVersion": 99, "cards": []}"#) }
        #expect(throws: (any Error).self) { _ = try useCase.execute(text: #"{"cards": [], "surprise": 1}"#) }
        #expect(throws: (any Error).self) { _ = try useCase.execute(text: #"{"cards": [{"quantity": 61, "name": "X"}]}"#) }
    }

    @Test
    func test_csvImport_italianHeadersSemicolonsAndIgnoredRows() throws {
        let csv = "quantità;nome;espansione;numero;sezione\n"
            + "4;Dreepy;TWM;128;pokemon\n"
            + "x;Broken;TWM;1;pokemon\n"
            + "4;Energia Fuoco;;;energia\n"
        let imported = try ParseDeckFileUseCase().execute(text: csv)
        #expect((imported.result.lines.count) == 2)
        #expect((imported.result.ignoredLines.count) == 1)
    }

    // MARK: - HTML extraction

    @Test
    func test_extract_limitlessStyleTableAndEntities() {
        let html = """
        <html><head><title>Deck</title><script>var x = "4 Fake SET 1";</script></head>
        <body><nav>Home</nav>
        <div class="decklist"><h3>Pok&eacute;mon: 4</h3>
        <table><tr><td>4</td><td>Dreepy</td><td>TWM</td><td>128</td></tr>
        <tr><td>2</td><td>Boss&#39;s Orders</td><td>PAL</td><td>172</td></tr></table>
        <p>Energy: 4<br class="sep"/>4 Basic Fire Energy SVE 2</p></div>
        <footer>copyright</footer></body></html>
        """
        let extracted = ExtractDecklistTextUseCase().execute(fetchedText: html)
        #expect(extracted != nil)
        #expect(extracted?.contains("4 Dreepy TWM 128") == true, Comment(rawValue: extracted ?? ""))
        #expect(extracted?.contains("Boss's Orders") == true, Comment(rawValue: extracted ?? ""))
        #expect(!(extracted?.contains("Fake") == true))
        #expect(!(extracted?.contains("copyright") == true))
    }

    @Test
    func test_extract_javascriptOnlyPageReturnsNil() {
        let html = "<html><body><div id=\"app\"></div><script>renderDeck()</script></body></html>"
        #expect((ExtractDecklistTextUseCase().execute(fetchedText: html)) == nil)
    }

    // MARK: - Helpers

    private func lineKey(_ line: DeckImportLine) -> String {
        "\(line.quantity)|\(line.name)|\(line.setCode)|\(line.collectorNumber)|\(line.section.rawValue)"
    }

    private func deckAndCards(
        from lines: [DeckImportLine]
    ) -> (deck: Deck, cards: [String: PokemonCard]) {
        var cards: [String: PokemonCard] = [:]
        var deckCards: [DeckCard] = []
        for line in lines {
            let id = "\(line.setCode.lowercased())-\(line.collectorNumber)"
            let cardType: CardType = switch line.section {
            case .pokemon: .pokemon
            case .trainer: .trainer
            case .energy: .energy
            case .unknown: .unknown
            }
            let card = TestCardFactory.make(.init(
                id: id, name: line.name, cardType: cardType,
                setCode: line.setCode.lowercased(), setAbbreviation: line.setCode,
                collectorNumberFull: line.collectorNumber,
                collectorNumberNumerator: line.collectorNumber
            ))
            cards[id] = card
            deckCards.append(DeckCard(
                variantID: id, functionalCardID: card.identity.functionalCardID,
                deckLimitID: card.identity.deckLimitID,
                section: line.section, quantity: line.quantity
            ))
        }
        return (Deck(name: "Dragapult", cards: deckCards), cards)
    }
}
