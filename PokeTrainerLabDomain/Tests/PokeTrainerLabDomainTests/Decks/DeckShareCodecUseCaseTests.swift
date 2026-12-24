import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class DeckShareCodecUseCaseTests {
    private let codec = DeckShareCodecUseCase()

    private func samplePayload() -> DeckSharePayload {
        DeckSharePayload(deckName: "Charizard ex", lines: [
            DeckImportLine(quantity: 4, name: "Charmander", setCode: "MEW", collectorNumber: "4", section: .pokemon),
            DeckImportLine(quantity: 4, name: "Rare Candy", setCode: "SVI", collectorNumber: "191", section: .trainer),
            DeckImportLine(quantity: 8, name: "Basic Fire Energy", setCode: "SVE", collectorNumber: "2", section: .energy)
        ])
    }

    @Test
    func testRoundTripPreservesPayload() throws {
        let encoded = try codec.encode(samplePayload())
        #expect(encoded.text.hasPrefix("PTLDECK1."))
        #expect(encoded.fitsQRCode)
        #expect((try codec.decode(encoded.text)) == samplePayload())
    }

    @Test
    func testDecklistTextParsesWithExistingParser() throws {
        let decoded = try codec.decode(codec.encode(samplePayload()).text)
        let parsed = ParseDeckImportUseCase().execute(text: decoded.decklistText)
        #expect((parsed.lines.count) == 3)
        #expect((parsed.lines.first?.section) == .pokemon)
        #expect((decoded.totalCards) == 16)
    }

    @Test
    func testTamperedPayloadFailsChecksum() throws {
        var text = try codec.encode(samplePayload()).text
        let index = text.index(text.startIndex, offsetBy: 12)
        text.replaceSubrange(index...index, with: text[index] == "A" ? "B" : "A")
        #expect() { _ = try codec.decode(text) } throws: { error in
            #expect(error as? DeckShareCodecError == .checksumMismatch
                || error as? DeckShareCodecError == .malformedPayload)
            return true
        }
    }

    @Test
    func testUnsupportedVersionIsDeclared() throws {
        let text = try codec.encode(samplePayload()).text
            .replacingOccurrences(of: "PTLDECK1.", with: "PTLDECK99.")
        #expect() { _ = try codec.decode(text) } throws: { error in
            #expect((error as? DeckShareCodecError) == .unsupportedVersion(99))
            return true
        }
    }

    @Test
    func testEmptyDeckAndGarbageAreRejected() {
        #expect() { _ = try codec.encode(DeckSharePayload(deckName: "Vuoto", lines: [])) } throws: { error in
            #expect((error as? DeckShareCodecError) == .emptyDeck)
            return true
        }
        #expect() { _ = try codec.decode("non un codice") } throws: { error in
            #expect((error as? DeckShareCodecError) == .malformedPayload)
            return true
        }
        #expect() { _ = try codec.decode(String(repeating: "a", count: 20_001)) } throws: { error in
            #expect((error as? DeckShareCodecError) == .payloadTooLarge(limit: DeckSharePayload.maxEncodedCharacters))
            return true
        }
    }

    @Test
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
        #expect((encoded.characterCount) > (DeckSharePayload.qrCharacterLimit))
        #expect(!(encoded.fitsQRCode))
        #expect((try codec.decode(encoded.text).lines.count) == 120)
    }
}

extension DeckShareCodecUseCaseTests {
    @Test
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
        #expect(throws: (any Error).self) { _ = try codec.encode(payload(name: "Charmander\n60 Evil SVE 1")) }
        #expect(throws: (any Error).self) { _ = try codec.encode(payload(name: "Char\u{0007}mander")) }
        #expect(throws: (any Error).self) { _ = try codec.encode(payload(deckName: "Deck\n60 Evil SVE 1")) }
        #expect(throws: (any Error).self) { _ = try codec.encode(payload(setCode: "")) }
        #expect(throws: (any Error).self) { _ = try codec.encode(payload(setCode: "ME W")) }
        #expect(throws: (any Error).self) { _ = try codec.encode(payload(collectorNumber: "")) }
        #expect(throws: (any Error).self) { _ = try codec.encode(payload(collectorNumber: "  ")) }
        #expect(throws: Never.self) { _ = try codec.encode(payload()) }
    }
}
