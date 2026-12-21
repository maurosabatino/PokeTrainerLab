import Foundation
import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class MalieFinishArtworkTests: XCTestCase {
    let sourceFront = URL(string: "https://assets.tcgdex.net/it/sv/sv08.5/044/high.webp")

    func testRealBallVariantsUseMatchingFrontAndDistinctEtchLayers() async throws {
        let pokeValue = await MalieFinishArtwork.images(for: sample(foil: "reverse+foil-poké-ball"))
        let masterValue = await MalieFinishArtwork.images(for: sample(foil: "reverse+foil-master-ball"))
        let poke = try XCTUnwrap(pokeValue)
        let master = try XCTUnwrap(masterValue)
        XCTAssertEqual(poke.front, master.front)
        XCTAssertNotEqual(poke.foil, master.foil)
        XCTAssertNotEqual(poke.etch, master.etch)
        XCTAssertEqual(poke.etch?.lastPathComponent, "sv8-5_it_044_sph.etch.png")
        XCTAssertEqual(master.etch?.lastPathComponent, "sv8-5_it_044_mph.etch.png")
        XCTAssertEqual(master.front?.lastPathComponent, "sv8-5_it_044_std.png")
    }

    func testPlainReverseUsesItsOwnFoilWithoutAnyBallRelief() async throws {
        let value = await MalieFinishArtwork.images(for: sample(foil: "reverse"))
        let images = try XCTUnwrap(value)
        XCTAssertEqual(images.foil?.lastPathComponent, "sv8-5_it_044_ph.foil.png")
        XCTAssertNil(images.etch)
    }

    func testHoloFullArtAndReverseBallBeyondPrismaticUseSeparateExactLayers() async throws {
        let fullArt = sample(
            foil: "holo", number: "138", archetype: nil,
            deckLimit: "decklimit_pokemon_mega-rayquaza-ex", set: "me06"
        )
        let ballFoil = sample(
            foil: "reverse+foil-masterball", number: "001", archetype: nil,
            deckLimit: "decklimit_pokemon_sewaddle", set: "sv10.5w"
        )
        let art = await MalieFinishArtwork.images(for: fullArt)
        let ball = await MalieFinishArtwork.images(for: ballFoil)
        XCTAssertEqual(art?.etch?.lastPathComponent, "me6_it_138_std.etch.png")
        XCTAssertEqual(ball?.foil?.lastPathComponent, "rsv10-5_it_001_mph.foil.png")
        XCTAssertNil(ball?.etch)
    }

    func testAnniversaryStampedHoloUsesEachExactItalianPrinting() async throws {
        let regular = await MalieFinishArtwork.images(for: sample(
            foil: "olografica+stamp-30th-anniversary", number: "071",
            archetype: "0xce3a0ed6", deckLimit: "decklimit_pokemon_sylveon-ex", set: "30th"
        ))
        let special = await MalieFinishArtwork.images(for: sample(
            foil: "holo+stamp-30th-anniversary", number: "153",
            archetype: nil, deckLimit: "decklimit_pokemon_sylveon-ex", set: "30th"
        ))
        XCTAssertEqual(regular?.front?.lastPathComponent, "me5-5_it_071_std.png")
        XCTAssertEqual(regular?.foil?.lastPathComponent, "me5-5_it_071_std.foil.png")
        XCTAssertNil(regular?.etch)
        XCTAssertEqual(special?.front?.lastPathComponent, "me5-5_it_153_std.png")
        XCTAssertEqual(special?.foil?.lastPathComponent, "me5-5_it_153_std.foil.png")
        XCTAssertEqual(special?.etch?.lastPathComponent, "me5-5_it_153_std.etch.png")

        let plain = await MalieFinishArtwork.images(for: sample(
            foil: "holo", number: "153", archetype: nil,
            deckLimit: "decklimit_pokemon_sylveon-ex", set: "30th"
        ))
        XCTAssertNil(plain, "Unstamped issues must not borrow a stamped front.")
    }

    func testBasicEnergySymbolsResolveTheExactItalianGoldPrinting() async {
        let gold = await MalieFinishArtwork.images(for: sample(
            foil: "holo", number: "230", archetype: "0xe70c9158",
            deckLimit: "decklimit_energy_basic-fire-energy", set: "sv03", cardType: .energy
        ))
        XCTAssertEqual(gold?.front?.lastPathComponent, "sv3_it_230_std.png")
        XCTAssertEqual(gold?.foil?.lastPathComponent, "sv3_it_230_std.foil.png")
        XCTAssertEqual(gold?.etch?.lastPathComponent, "sv3_it_230_std.etch.png")

        let wrongType = await MalieFinishArtwork.images(for: sample(
            foil: "holo", number: "230", archetype: nil,
            deckLimit: "decklimit_energy_basic-water-energy", set: "sv03", cardType: .energy
        ))
        XCTAssertNil(wrongType)
    }

    func testUnknownAndNonStandardVariantsDoNotBorrowAnyArt() async {
        let disqualified = [
            sample(foil: "regular"),
            sample(foil: "holo+stamp-league"),
            sample(foil: "reverse+foil-master-ball+stamp-league"),
            sample(foil: "reverse+foil-poke-ball+size-jumbo"),
            sample(foil: "reverse+foil-poke-ball", language: .japanese),
            sample(foil: "reverse+foil-poke-ball", number: "888"),
            sample(foil: "reverse+foil-poke-ball", archetype: "other"),
            sample(foil: "reverse+foil-poke-ball", deckLimit: "unknown"),
            sample(foil: "reverse", number: "099", archetype: nil,
                   deckLimit: "decklimit_pokemon_munkidori", set: "me02.5")
        ]
        for card in disqualified {
            let value = await MalieFinishArtwork.images(for: card)
            XCTAssertNil(value, card.id)
        }
    }

    func testUsesTheRequestedLanguageWithoutRewritingTheCard() async throws {
        let card = sample(foil: "reverse+foil-pokeball", language: .english, archetype: nil)
        let value = await MalieFinishArtwork.images(for: card)
        let images = try XCTUnwrap(value)
        XCTAssertEqual(images.etch?.lastPathComponent, "sv8-5_en_044_sph.etch.png")
        XCTAssertEqual(card.images.front, sourceFront)
        XCTAssertNil(card.images.etch)
        XCTAssertEqual(card.identity.variantID, "sv08.5-044_en-US__reverse+foil-pokeball")
    }

    private func sample(
        foil: String,
        language: CardLanguage = .appDefault,
        number: String = "044",
        archetype: String? = "0x4610268d",
        deckLimit: String = "decklimit_pokemon_munkidori",
        set: String = "sv08.5",
        cardType: CardType = .pokemon
    ) -> CardSummary {
        let id = "\(set)-\(number)_\(language.identifier)__\(foil)"
        return CardSummary(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: "munkidori", deckLimitID: deckLimit,
                localizedNameKey: "munkidori", archetypeID: archetype
            ),
            name: "Munkidori", cardType: cardType, language: language, setCode: set,
            collectorNumber: CollectorNumber(full: number, numerator: number, denominator: "", numeric: Int(number)),
            foil: CardFoil(type: foil), sourceProvider: .tcgDex, images: CardImages(front: sourceFront)
        )
    }
}
