import XCTest
@testable import PokeTrainerLabDomain

final class DeckShareCodecUseCaseTests: XCTestCase {
    private let codec = DeckShareCodecUseCase()

    private func samplePayload() -> DeckSharePayload {
        DeckSharePayload(deckName: "Charizard ex", lines: [
            DeckImportLine(quantity: 4, name: "Charmander", setCode: "MEW", collectorNumber: "4", section: .pokemon),
            DeckImportLine(quantity: 4, name: "Rare Candy", setCode: "SVI", collectorNumber: "191", section: .trainer),
            DeckImportLine(quantity: 8, name: "Basic Fire Energy", setCode: "SVE", collectorNumber: "2", section: .energy)
        ])
    }

    func testRoundTripPreservesPayload() throws {
        let encoded = try codec.encode(samplePayload())
        XCTAssertTrue(encoded.text.hasPrefix("PTLDECK1."))
        XCTAssertTrue(encoded.fitsQRCode)
        XCTAssertEqual(try codec.decode(encoded.text), samplePayload())
    }

    func testDecklistTextParsesWithExistingParser() throws {
        let decoded = try codec.decode(codec.encode(samplePayload()).text)
        let parsed = ParseDeckImportUseCase().execute(text: decoded.decklistText)
        XCTAssertEqual(parsed.lines.count, 3)
        XCTAssertEqual(parsed.lines.first?.section, .pokemon)
        XCTAssertEqual(decoded.totalCards, 16)
    }

    func testTamperedPayloadFailsChecksum() throws {
        var text = try codec.encode(samplePayload()).text
        let index = text.index(text.startIndex, offsetBy: 12)
        text.replaceSubrange(index...index, with: text[index] == "A" ? "B" : "A")
        XCTAssertThrowsError(try codec.decode(text)) { error in
            XCTAssertTrue(
                error as? DeckShareCodecError == .checksumMismatch
                    || error as? DeckShareCodecError == .malformedPayload
            )
        }
    }

    func testUnsupportedVersionIsDeclared() throws {
        let text = try codec.encode(samplePayload()).text
            .replacingOccurrences(of: "PTLDECK1.", with: "PTLDECK99.")
        XCTAssertThrowsError(try codec.decode(text)) { error in
            XCTAssertEqual(error as? DeckShareCodecError, .unsupportedVersion(99))
        }
    }

    func testEmptyDeckAndGarbageAreRejected() {
        XCTAssertThrowsError(try codec.encode(DeckSharePayload(deckName: "Vuoto", lines: []))) { error in
            XCTAssertEqual(error as? DeckShareCodecError, .emptyDeck)
        }
        XCTAssertThrowsError(try codec.decode("non un codice")) { error in
            XCTAssertEqual(error as? DeckShareCodecError, .malformedPayload)
        }
        XCTAssertThrowsError(try codec.decode(String(repeating: "a", count: 20_001))) { error in
            XCTAssertEqual(
                error as? DeckShareCodecError,
                .payloadTooLarge(limit: DeckSharePayload.maxEncodedCharacters)
            )
        }
    }

    func testOversizedDeckDoesNotClaimToFitQR() throws {
        // Deterministic pseudo-random names defeat compression, like a
        // deck full of long unresolved lines would.
        var generator = SeededRandomNumberGenerator(seed: 42)
        let lines = (0..<120).map { index in
            DeckImportLine(
                quantity: 1,
                name: "Card \(index) \(generator.next()) \(generator.next())",
                setCode: "SVI", collectorNumber: "\(index)", section: .pokemon
            )
        }
        let encoded = try codec.encode(DeckSharePayload(deckName: "Grande", lines: lines))
        XCTAssertGreaterThan(encoded.characterCount, DeckSharePayload.qrCharacterLimit)
        XCTAssertFalse(encoded.fitsQRCode)
        XCTAssertEqual(try codec.decode(encoded.text).lines.count, 120)
    }
}

extension DeckShareCodecUseCaseTests {
    func testNewlineControlAndEmptyTokenFieldsAreRejected() {
        let codec = DeckShareCodecUseCase()
        func payload(
            deckName: String = "Deck", name: String = "Charmander",
            setCode: String = "MEW", collectorNumber: String = "4"
        ) -> DeckSharePayload {
            DeckSharePayload(deckName: deckName, lines: [
                DeckImportLine(
                    quantity: 4, name: name, setCode: setCode,
                    collectorNumber: collectorNumber, section: .pokemon
                )
            ])
        }
        // A newline in a rendered field would inject a decklist line.
        XCTAssertThrowsError(try codec.encode(payload(name: "Charmander\n60 Evil SVE 1")))
        XCTAssertThrowsError(try codec.encode(payload(name: "Char\u{0007}mander")))
        XCTAssertThrowsError(try codec.encode(payload(deckName: "Deck\n60 Evil SVE 1")))
        XCTAssertThrowsError(try codec.encode(payload(setCode: "")))
        XCTAssertThrowsError(try codec.encode(payload(setCode: "ME W")))
        XCTAssertThrowsError(try codec.encode(payload(collectorNumber: "")))
        XCTAssertThrowsError(try codec.encode(payload(collectorNumber: "  ")))
        XCTAssertNoThrow(try codec.encode(payload()))
    }
}
