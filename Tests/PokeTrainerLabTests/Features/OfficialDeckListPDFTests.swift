import PDFKit
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class OfficialDeckListPDFTests: XCTestCase {
    func test_renderer_producesSingleA4PageForTypicalDeck() throws {
        let data = OfficialDeckListPDFRenderer().pdfData(input(document: typicalDocument()))
        XCTAssertTrue(data.starts(with: Array("%PDF".utf8)))
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(pdf.pageCount, 1)
        let bounds = try XCTUnwrap(pdf.page(at: 0)).bounds(for: .mediaBox)
        XCTAssertEqual(bounds.width, OfficialDeckListPDFRenderer.pageSize.width, accuracy: 1)
        XCTAssertEqual(bounds.height, OfficialDeckListPDFRenderer.pageSize.height, accuracy: 1)
        let text = try XCTUnwrap(pdf.page(at: 0)).string ?? ""
        XCTAssertTrue(text.contains("Play! Pokémon Deck List"))
        XCTAssertTrue(text.contains("TOTAL CARDS: 60 / 60"))
    }

    func test_renderer_flowsLongSectionsOntoFurtherPages() throws {
        var document = typicalDocument()
        document = OfficialDeckListDocument(
            deckName: document.deckName, format: document.format,
            playerName: document.playerName, playerID: document.playerID,
            dateOfBirthText: document.dateOfBirthText,
            ageDivision: document.ageDivision,
            pokemonRows: (0..<60).map { index in
                OfficialDeckListPokemonRow(
                    quantity: 1, name: "Pokémon \(index)", setAbbreviation: "TWM",
                    collectorNumber: "\(index)", regulationMark: "H"
                )
            },
            trainerRows: (0..<40).map { index in
                OfficialDeckListNameRow(quantity: 1, name: "Trainer \(index)")
            },
            energyRows: document.energyRows,
            unresolvedRows: [OfficialDeckListUnresolvedRow(quantity: 2, label: "ghost-id")],
            missingFields: [], missingRegulationMarkCount: 0
        )
        let data = OfficialDeckListPDFRenderer().pdfData(
            input(document: document, warningLines: ["Unresolved:"])
        )
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertGreaterThan(pdf.pageCount, 1)
        let allText = (0..<pdf.pageCount)
            .compactMap { pdf.page(at: $0)?.string }
            .joined(separator: "\n")
        XCTAssertTrue(allText.contains("ghost-id"))
        XCTAssertTrue(allText.contains("Trainer 39"))
    }

    func test_draft_splitsLegacyDisplayNameAndAppliesIdentity() {
        var profile = UserProfile.default
        profile.displayName = "Mauro Sabatino"
        var draft = PlayIdentityDraft(profile: profile)
        XCTAssertEqual(draft.firstName, "Mauro")
        XCTAssertEqual(draft.lastName, "Sabatino")

        draft.playerID = " 1234567 "
        draft.hasDateOfBirth = true
        draft.dateOfBirth = PlayerBirthDate(year: 1990, month: 3, day: 14).date()
            ?? Date(timeIntervalSince1970: 0)
        let updated = draft.applied(to: profile)
        XCTAssertEqual(updated.playerID, "1234567")
        XCTAssertEqual(updated.dateOfBirth, PlayerBirthDate(year: 1990, month: 3, day: 14))
        XCTAssertEqual(updated.displayName, "Mauro Sabatino")
        XCTAssertEqual(updated.competitiveFormat, profile.competitiveFormat)
    }

    private func input(
        document: OfficialDeckListDocument, warningLines: [String] = []
    ) -> OfficialDeckListPDFRenderer.Input {
        OfficialDeckListPDFRenderer.Input(
            document: document, warningLines: warningLines
        )
    }

    private func typicalDocument() -> OfficialDeckListDocument {
        OfficialDeckListDocument(
            deckName: "Dragapult", format: .standard,
            playerName: "Mauro Sabatino", playerID: "1234567",
            dateOfBirthText: "03/14/1990", ageDivision: .masters,
            pokemonRows: (0..<14).map { index in
                OfficialDeckListPokemonRow(
                    quantity: index == 0 ? 4 : 1, name: "Pokémon \(index)",
                    setAbbreviation: "TWM", collectorNumber: "\(index + 1)",
                    regulationMark: "H"
                )
            },
            trainerRows: (0..<12).map { index in
                OfficialDeckListNameRow(
                    quantity: index == 0 ? 4 : 2, name: "Trainer \(index)"
                )
            },
            energyRows: [OfficialDeckListNameRow(quantity: 17, name: "Basic Energy")],
            unresolvedRows: [], missingFields: [], missingRegulationMarkCount: 0
        )
    }
}
