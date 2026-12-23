import Foundation
import Testing
@testable import PokeTrainerLabDomain

/// Deterministic fuzzing of the user-input parsers (collection CSV,
/// ban-list JSON, decklist text). Mutations are generated from a fixed
/// seed, so a failure reproduces exactly; the assertions are invariants
/// (typed error or bounded, self-consistent output), never exact output
/// for mutated input. The property under test is that malformed input
/// can neither crash, hang, nor be silently accepted as valid data.
@Suite(.serialized)
final class ImportFuzzTests {
    /// One deterministic mutation of a seed input.
    private struct Mutation {
        let seed: UInt64
        let bytes: [UInt8]
    }

    private func mutations(of seed: String, count: Int = 300) -> [Mutation] {
        let original = [UInt8](seed.utf8)
        // Characters that stress each parser's structure handling.
        let alphabet: [UInt8] = [UInt8]("\";,:\n\r\t{}[]0123456789-+.eEtruefalsn\\/".utf8)
        return (0 ..< count).map { index in
            var rng = SeededRandomNumberGenerator(seed: 0xF00D &+ UInt64(index))
            var bytes = original
            let edits = 1 + Int(rng.next() % 6)
            for _ in 0 ..< edits where !bytes.isEmpty {
                let position = Int(rng.next() % UInt64(bytes.count))
                switch rng.next() % 4 {
                case 0: bytes[position] = alphabet[Int(rng.next() % UInt64(alphabet.count))]
                case 1: bytes.remove(at: position)
                case 2: bytes.insert(alphabet[Int(rng.next() % UInt64(alphabet.count))], at: position)
                default: bytes = Array(bytes.prefix(position))
                }
            }
            return Mutation(seed: UInt64(index), bytes: bytes)
        }
    }

    @Test
    func test_fuzz_collectionCSV_neverCrashesAndRowsStayValid() {
        let seed = """
        Type,Locale,Id,Number,Name,Variant,Quantity
        collection,en-US,sv10-1,1,Bulbasaur,Normal,3
        collection,it-IT,sv10-2,2,"Ivysaur, the second",Reverse Holo,1
        wishlist,en-US,sv10-3,3,Venusaur,Normal,1
        """
        let useCase = ParseCollectionCSVUseCase()
        for mutation in mutations(of: seed) {
            let text = String(decoding: mutation.bytes, as: UTF8.self)
            do {
                let parsed = try useCase.execute(text)
                for row in parsed.rows {
                    #expect((row.quantity) > 0, Comment(rawValue: "seed \(mutation.seed)"))
                    #expect((row.quantity) <= 1_000_000, Comment(rawValue: "seed \(mutation.seed)"))
                    #expect(!(row.cardID.isEmpty), Comment(rawValue: "seed \(mutation.seed)"))
                }
                #expect((parsed.skippedRows) >= 0, Comment(rawValue: "seed \(mutation.seed)"))
            } catch {
                #expect(error is CollectionImportError, Comment(rawValue: "seed \(mutation.seed): \(error)"))
            }
        }
    }

    @Test
    func test_fuzz_banListJSON_neverCrashesAndAcceptedDocumentsStayValid() {
        let seed = """
        {"schemaVersion":1,"source":"fuzz","updatedAt":"2026-01-01",
         "standard":[{"cardName":"Charizard ex","setAbbreviation":"DRI"}],
         "expanded":[{"cardName":"Forest of Giant Plants"}]}
        """
        let useCase = ParseBanListDocumentUseCase()
        for mutation in mutations(of: seed) {
            do {
                let document = try useCase.execute(data: Data(mutation.bytes))
                #expect((document.schemaVersion) == (BanListDocument.currentSchemaVersion))
                let total = document.standard.count + document.expanded.count
                #expect(total > 0, Comment(rawValue: "seed \(mutation.seed)"))
                #expect(total <= (ParseBanListDocumentUseCase.maxEntries))
                for entry in document.standard + document.expanded {
                    #expect(!(entry.cardName.isEmpty), Comment(rawValue: "seed \(mutation.seed)"))
                    #expect((entry.cardName.count) <= (ParseBanListDocumentUseCase.maxCardNameLength))
                }
            } catch {
                #expect(error is BanListImportError, Comment(rawValue: "seed \(mutation.seed): \(error)"))
            }
        }
    }

    @Test
    func test_fuzz_decklistText_neverCrashesAndLinesStayValid() {
        let seed = """
        Pokémon: 2
        4 Charizard ex DRI 125
        2 Pidgey MEW 16
        Trainer: 1
        4 Ultra Ball SVI 196
        Energy: 1
        8 Basic Fire Energy SVE 2
        Total Cards: 60
        """
        let useCase = ParseDeckImportUseCase()
        for mutation in mutations(of: seed) {
            let text = String(decoding: mutation.bytes, as: UTF8.self)
            let result = useCase.execute(text: text)
            for line in result.lines {
                #expect(ParseDeckImportUseCase.quantityRange.contains(line.quantity), Comment(rawValue: "seed \(mutation.seed)"))
                #expect(!(line.name.isEmpty), Comment(rawValue: "seed \(mutation.seed)"))
                #expect((line.setCode) == (line.setCode.uppercased()), Comment(rawValue: "seed \(mutation.seed)"))
            }
        }
    }

    /// Pathological sizes, separately from mutations: each parser must
    /// reject or bound them instead of allocating without limit.
    @Test
    func test_fuzz_pathologicalInputs_areBounded() {
        let csv = ParseCollectionCSVUseCase()
        let hugeQuantity = """
        Type,Locale,Id,Number,Name,Variant,Quantity
        collection,en-US,sv10-1,1,Bulbasaur,Normal,99999999999999999999999999
        """
        let parsed = try? csv.execute(hugeQuantity)
        #expect((parsed?.rows.count) == 0)
        #expect((parsed?.issues.count) == 1)

        let banList = ParseBanListDocumentUseCase()
        let hugeVersion = Data(#"{"schemaVersion":1e30,"standard":[{"cardName":"X"}]}"#.utf8)
        #expect() { _ = try banList.execute(data: hugeVersion) } throws: { error in
            #expect(error is BanListImportError, Comment(rawValue: "\(error)"))
            return true
        }
        let deepNesting = Data(String(repeating: "[", count: 10_000).utf8)
        #expect(throws: (any Error).self) { _ = try banList.execute(data: deepNesting) }

        let decklist = ParseDeckImportUseCase()
        let hugeLine = "99999999999999999999999999 Charizard ex DRI 125"
        #expect(decklist.execute(text: hugeLine).lines.isEmpty)
        let manyLines = Array(repeating: "4 Charizard ex DRI 125", count: 10_000)
            .joined(separator: "\n")
        // Duplicates merge (chunked at 60): 500 processed lines of 4.
        let capped = decklist.execute(text: manyLines)
        #expect((capped.totalCards) == (ParseDeckImportUseCase.maxLines * 4))
        #expect(capped.warnings.contains(.inputTruncated))
    }
}
