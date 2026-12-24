import Foundation
import Testing
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

@Suite(.serialized)
final class MalieFinishArtworkTests {
    let sourceFront = URL(string: "https://assets.tcgdex.net/it/sv/sv08.5/044/high.webp")

    @Test
    func testRealBallVariantsUseMatchingFrontAndDistinctEtchLayers() async throws {
        let pokeValue = await MalieFinishArtwork.images(for: sample(foil: "reverse+foil-poké-ball"))
        let masterValue = await MalieFinishArtwork.images(for: sample(foil: "reverse+foil-master-ball"))
        let poke = try #require(pokeValue)
        let master = try #require(masterValue)
        #expect((poke.front) == (master.front))
        #expect((poke.foil) != (master.foil))
        #expect((poke.etch) != (master.etch))
        #expect((poke.etch?.lastPathComponent) == "sv8-5_it_044_sph.etch.png")
        #expect((master.etch?.lastPathComponent) == "sv8-5_it_044_mph.etch.png")
        #expect((master.front?.lastPathComponent) == "sv8-5_it_044_std.png")
    }

    @Test
    func testPlainReverseUsesItsOwnFoilWithoutAnyBallRelief() async throws {
        let value = await MalieFinishArtwork.images(for: sample(foil: "reverse"))
        let images = try #require(value)
        #expect((images.foil?.lastPathComponent) == "sv8-5_it_044_ph.foil.png")
        #expect((images.etch) == nil)
    }

    @Test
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
        #expect((art?.etch?.lastPathComponent) == "me6_it_138_std.etch.png")
        #expect((ball?.foil?.lastPathComponent) == "rsv10-5_it_001_mph.foil.png")
        #expect((ball?.etch) == nil)
    }

    @Test
    func testAnniversaryStampedHoloUsesEachExactItalianPrinting() async throws {
        let regular = await MalieFinishArtwork.images(for: sample(
            foil: "olografica+stamp-30th-anniversary", number: "071",
            archetype: "0xce3a0ed6", deckLimit: "decklimit_pokemon_sylveon-ex", set: "30th"
        ))
        let special = await MalieFinishArtwork.images(for: sample(
            foil: "holo+stamp-30th-anniversary", number: "153",
            archetype: nil, deckLimit: "decklimit_pokemon_sylveon-ex", set: "30th"
        ))
        #expect((regular?.front?.lastPathComponent) == "me5-5_it_071_std.png")
        #expect((regular?.foil?.lastPathComponent) == "me5-5_it_071_std.foil.png")
        #expect((regular?.etch) == nil)
        #expect((special?.front?.lastPathComponent) == "me5-5_it_153_std.png")
        #expect((special?.foil?.lastPathComponent) == "me5-5_it_153_std.foil.png")
        #expect((special?.etch?.lastPathComponent) == "me5-5_it_153_std.etch.png")

        let plain = await MalieFinishArtwork.images(for: sample(
            foil: "holo", number: "153", archetype: nil,
            deckLimit: "decklimit_pokemon_sylveon-ex", set: "30th"
        ))
        #expect(plain == nil, Comment(rawValue: "Unstamped issues must not borrow a stamped front."))
    }

    @Test
    func testBasicEnergySymbolsResolveTheExactItalianGoldPrinting() async {
        let gold = await MalieFinishArtwork.images(for: sample(
            foil: "holo", number: "230", archetype: "0xe70c9158",
            deckLimit: "decklimit_energy_basic-fire-energy", set: "sv03", cardType: .energy
        ))
        #expect((gold?.front?.lastPathComponent) == "sv3_it_230_std.png")
        #expect((gold?.foil?.lastPathComponent) == "sv3_it_230_std.foil.png")
        #expect((gold?.etch?.lastPathComponent) == "sv3_it_230_std.etch.png")

        let wrongType = await MalieFinishArtwork.images(for: sample(
            foil: "holo", number: "230", archetype: nil,
            deckLimit: "decklimit_energy_basic-water-energy", set: "sv03", cardType: .energy
        ))
        #expect(wrongType == nil)
    }

    @Test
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
            #expect(value == nil, Comment(rawValue: card.id))
        }
    }

    @Test
    func testUsesTheRequestedLanguageWithoutRewritingTheCard() async throws {
        let card = sample(foil: "reverse+foil-pokeball", language: .english, archetype: nil)
        let value = await MalieFinishArtwork.images(for: card)
        let images = try #require(value)
        #expect((images.etch?.lastPathComponent) == "sv8-5_en_044_sph.etch.png")
        #expect((card.images.front) == sourceFront)
        #expect((card.images.etch) == nil)
        #expect((card.identity.variantID) == "sv08.5-044_en-US__reverse+foil-pokeball")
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
