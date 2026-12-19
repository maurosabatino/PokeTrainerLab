import XCTest
@testable import PokeTrainerLabDomain

final class ResolveCardFormatLegalityUseCaseTests: XCTestCase {

    private let useCase = ResolveCardFormatLegalityUseCase()

    func test_standardCard_isLegalInStandardAndExpanded() {
        let card = TestCardFactory.make(.init(id: "s1", name: "Current", regulationMark: "I"))
        XCTAssertTrue(useCase.execute(card: card, format: .standard))
        XCTAssertTrue(useCase.execute(card: card, format: .expanded))
        XCTAssertTrue(useCase.execute(card: card, format: .unlimited))
    }

    func test_rotatedCard_isIllegalInStandardButLegalInExpanded() {
        let card = TestCardFactory.make(.init(id: "r1", name: "Rotated", regulationMark: "G"))
        XCTAssertFalse(useCase.execute(card: card, format: .standard))
        XCTAssertTrue(useCase.execute(card: card, format: .expanded))
    }

    func test_missingRegulationMark_isNotProvenLegalInStandardOrExpanded() {
        // Pre-regulation-mark printings carry no mark in the model: the
        // filter must not claim them legal in either competitive format.
        let card = TestCardFactory.make(.init(id: "old1", name: "Old", regulationMark: nil))
        XCTAssertFalse(useCase.execute(card: card, format: .standard))
        XCTAssertFalse(useCase.execute(card: card, format: .expanded))
        XCTAssertTrue(useCase.execute(card: card, format: .unlimited))
    }

    func test_unknownRegulationMark_isNotProvenLegal() {
        let card = TestCardFactory.make(.init(id: "u1", name: "Unknown", regulationMark: "Z"))
        XCTAssertFalse(useCase.execute(card: card, format: .standard))
        XCTAssertFalse(useCase.execute(card: card, format: .expanded))
    }

    func test_emptyRegulationMark_isNotProvenLegal() {
        let card = TestCardFactory.make(.init(id: "e0", name: "Empty", regulationMark: ""))
        XCTAssertFalse(useCase.execute(card: card, format: .standard))
        XCTAssertFalse(useCase.execute(card: card, format: .expanded))
    }

    func test_basicEnergy_isLegalInEveryFormatWithoutMark() {
        let energy = TestCardFactory.make(.init(
            id: "be1", name: "Basic Energy", cardType: .energy,
            regulationMark: nil, energyKind: .basic
        ))
        XCTAssertTrue(useCase.execute(card: energy, format: .standard))
        XCTAssertTrue(useCase.execute(card: energy, format: .expanded))
    }

    func test_specialEnergy_followsItsRegulationMark() {
        let rotated = TestCardFactory.make(.init(
            id: "se1", name: "Special Energy", cardType: .energy,
            regulationMark: "F", energyKind: .special
        ))
        XCTAssertFalse(useCase.execute(card: rotated, format: .standard))
        XCTAssertTrue(useCase.execute(card: rotated, format: .expanded))
    }

    func test_expandedEraSetWithoutMark_isLegalInExpandedUnknownInStandard() {
        let card = TestCardFactory.make(.init(
            id: "bw7-1", name: "Old Expanded", setCode: "bw7", regulationMark: nil
        ))
        XCTAssertEqual(useCase.resolve(card: card, format: .expanded), .legal)
        XCTAssertEqual(useCase.resolve(card: card, format: .standard), .unknown)
        XCTAssertTrue(useCase.execute(card: card, format: .expanded))
    }

    func test_preExpandedSetWithoutMark_isIllegalInExpanded() {
        let card = TestCardFactory.make(.init(
            id: "base1-1", name: "Base Era", setCode: "base1", regulationMark: nil
        ))
        XCTAssertEqual(useCase.resolve(card: card, format: .expanded), .illegal)
        XCTAssertTrue(useCase.isFlaggedInDeckValidation(card: card, format: .expanded))
    }

    func test_unrecognisedSetWithoutMark_isUnknownInExpandedAndNotFlagged() {
        let card = TestCardFactory.make(.init(
            id: "promo-1", name: "Promo", setCode: "promo", regulationMark: nil
        ))
        XCTAssertEqual(useCase.resolve(card: card, format: .expanded), .unknown)
        XCTAssertFalse(useCase.isFlaggedInDeckValidation(card: card, format: .expanded))
        XCTAssertTrue(useCase.isFlaggedInDeckValidation(card: card, format: .standard))
    }

    func test_banList_flagsMatchingPrintingInCompetitiveFormatsOnly() {
        let card = TestCardFactory.make(.init(
            id: "bw7-2", name: "Banned Card", setCode: "bw7", setAbbreviation: "PLS",
            regulationMark: nil
        ))
        let banList = FormatBanList(entries: [
            FormatBanList.Entry(cardName: "banned card", setAbbreviation: "PLS")
        ])
        XCTAssertEqual(useCase.resolve(card: card, format: .expanded, banList: banList), .illegal)
        XCTAssertEqual(useCase.resolve(card: card, format: .standard, banList: banList), .illegal)
        XCTAssertEqual(useCase.resolve(card: card, format: .unlimited, banList: banList), .legal)
    }

    func test_banList_otherPrintingOfSameName_isNotBanned() {
        let card = TestCardFactory.make(.init(
            id: "sv01-2", name: "Banned Card", setCode: "sv01", setAbbreviation: "SVI",
            regulationMark: "G"
        ))
        let banList = FormatBanList(entries: [
            FormatBanList.Entry(cardName: "Banned Card", setAbbreviation: "PLS")
        ])
        XCTAssertEqual(useCase.resolve(card: card, format: .expanded, banList: banList), .legal)
    }
}
