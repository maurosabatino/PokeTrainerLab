import XCTest
@testable import PokeTrainerLab

final class ValidateDeckFormatTests: XCTestCase {
    private let sut = ValidateDeckUseCase()

    func test_execute_standardFormat_allLegalMarks_noFormatIssues() {
        let legalMarks = ["H", "I", "J"]
        let cards = legalMarks.enumerated().map { idx, mark in
            TestPokemonCardFactory.make(
                id: "card_\(idx)",
                name: "Card \(idx)",
                cardType: .pokemon,
                setCode: "TST",
                collectorNumber: "\(idx + 1)",
                functionalCardID: "func_\(idx)",
                deckLimitID: "limit_\(idx)",
                regulationMark: mark
            )
        }

        let deckCards = cards.map { card in
            DeckCard(
                variantID: card.id,
                functionalCardID: card.identity.functionalCardID,
                deckLimitID: card.identity.deckLimitID,
                section: .pokemon,
                quantity: 4
            )
        }

        // Fill to 60 with a legal card
        let filler = TestPokemonCardFactory.make(
            id: "filler_1",
            name: "Filler",
            cardType: .pokemon,
            setCode: "TST",
            collectorNumber: "99",
            functionalCardID: "func_filler",
            deckLimitID: "limit_filler",
            regulationMark: "I"
        )
        let fillerCard = DeckCard(
            variantID: filler.id,
            functionalCardID: filler.identity.functionalCardID,
            deckLimitID: filler.identity.deckLimitID,
            section: .pokemon,
            quantity: 48
        )

        let deck = Deck(name: "Standard Legal", cards: deckCards + [fillerCard])
        let catalog = cards + [filler]

        let issues = sut.execute(deck: deck, catalog: catalog, format: .standard)

        let formatIssues = issues.filter {
            if case .illegalInFormat = $0 { return true }
            return false
        }
        XCTAssertTrue(formatIssues.isEmpty)
    }

    func test_execute_standardFormat_markJ_isLegal() {
        let card = TestPokemonCardFactory.make(
            id: "sv10_1",
            name: "Torchic",
            cardType: .pokemon,
            setCode: "DRI",
            collectorNumber: "40",
            functionalCardID: "func_torchic",
            deckLimitID: "Torchic",
            regulationMark: "J"
        )
        let deckCard = DeckCard(
            variantID: card.id,
            functionalCardID: card.identity.functionalCardID,
            deckLimitID: card.identity.deckLimitID,
            section: .pokemon,
            quantity: 1
        )

        let issues = sut.execute(deck: Deck(name: "J Deck", cards: [deckCard]), catalog: [card], format: .standard)

        XCTAssertFalse(issues.contains(.illegalInFormat(cardName: "Torchic", regulationMark: "J")))
    }

    func test_execute_standardFormat_rotatedMarks_areIllegal() {
        for mark in ["E", "F", "G"] {
            let card = TestPokemonCardFactory.make(
                id: "rotated_\(mark)",
                name: "Rotated \(mark)",
                cardType: .pokemon,
                setCode: "ROT",
                collectorNumber: "1",
                functionalCardID: "func_rotated_\(mark)",
                deckLimitID: "limit_rotated_\(mark)",
                regulationMark: mark
            )
            let deckCard = DeckCard(
                variantID: card.id,
                functionalCardID: card.identity.functionalCardID,
                deckLimitID: card.identity.deckLimitID,
                section: .pokemon,
                quantity: 1
            )

            let issues = sut.execute(
                deck: Deck(name: "Rotated Deck", cards: [deckCard]),
                catalog: [card],
                format: .standard
            )

            XCTAssertTrue(
                issues.contains(.illegalInFormat(cardName: "Rotated \(mark)", regulationMark: mark)),
                "Mark \(mark) should be illegal in Standard"
            )
        }
    }

    func test_execute_standardFormat_expandedCard_reportsIllegal() {
        let expandedCard = TestPokemonCardFactory.make(
            id: "cel_1",
            name: "Celebi V",
            cardType: .pokemon,
            setCode: "CEL",
            collectorNumber: "1",
            functionalCardID: "func_celebi_v",
            deckLimitID: "limit_celebi-v",
            regulationMark: "D"
        )

        let deck = Deck(
            name: "Expanded in Standard",
            cards: [
                DeckCard(
                    variantID: expandedCard.id,
                    functionalCardID: expandedCard.identity.functionalCardID,
                    deckLimitID: expandedCard.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 1
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [expandedCard], format: .standard)

        XCTAssertTrue(
            issues.contains(
                .illegalInFormat(cardName: "Celebi V", regulationMark: "D")
            )
        )
    }

    func test_execute_standardFormat_nilRegulationMark_reportsIllegal() {
        let oldCard = TestPokemonCardFactory.make(
            id: "old_1",
            name: "Old Card",
            cardType: .pokemon,
            setCode: "OLD",
            collectorNumber: "1",
            functionalCardID: "func_old",
            deckLimitID: "limit_old",
            regulationMark: nil
        )

        let deck = Deck(
            name: "Old Card Deck",
            cards: [
                DeckCard(
                    variantID: oldCard.id,
                    functionalCardID: oldCard.identity.functionalCardID,
                    deckLimitID: oldCard.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 1
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [oldCard], format: .standard)

        XCTAssertTrue(
            issues.contains(
                .illegalInFormat(cardName: "Old Card", regulationMark: nil)
            )
        )
    }

    func test_execute_standardFormat_basicEnergy_alwaysLegal() {
        let basicEnergy = TestPokemonCardFactory.make(
            id: "sve_1",
            name: "Grass Energy",
            cardType: .energy,
            setCode: "SVE",
            collectorNumber: "1",
            functionalCardID: "func_grass_energy",
            deckLimitID: "limit_grass-energy",
            regulationMark: nil,
            energyDetails: EnergyDetails(kind: .basic)
        )

        let deck = Deck(
            name: "Basic Energy Deck",
            cards: [
                DeckCard(
                    variantID: basicEnergy.id,
                    functionalCardID: basicEnergy.identity.functionalCardID,
                    deckLimitID: basicEnergy.identity.deckLimitID,
                    section: .energy,
                    quantity: 20
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [basicEnergy], format: .standard)

        let formatIssues = issues.filter {
            if case .illegalInFormat = $0 { return true }
            return false
        }
        XCTAssertTrue(formatIssues.isEmpty, "Basic Energy should always be legal regardless of regulation mark")
    }

    func test_execute_expandedFormat_noFormatIssues() {
        let expandedCard = TestPokemonCardFactory.make(
            id: "cel_1",
            name: "Celebi V",
            cardType: .pokemon,
            setCode: "CEL",
            collectorNumber: "1",
            functionalCardID: "func_celebi_v",
            deckLimitID: "limit_celebi-v",
            regulationMark: "D"
        )

        let deck = Deck(
            name: "Expanded Deck",
            cards: [
                DeckCard(
                    variantID: expandedCard.id,
                    functionalCardID: expandedCard.identity.functionalCardID,
                    deckLimitID: expandedCard.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 1
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [expandedCard], format: .expanded)

        let formatIssues = issues.filter {
            if case .illegalInFormat = $0 { return true }
            return false
        }
        XCTAssertTrue(formatIssues.isEmpty, "Expanded format should not report illegal cards")
    }
}
