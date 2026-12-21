import XCTest
@testable import PokeTrainerLabDomain

final class FindCatalogPrintingsUseCaseTests: XCTestCase {
    func testBossOrdersAcrossSetsAndCharacterSubtitles() async throws {
        let current = TestCardFactory.make(.init(id: "me01-114", name: "Ordini del Capo", cardType: .trainer,
            setCode: "me01", deckLimitID: "decklimit_trainer_boss's-orders", language: .appDefault))
        let paldea = TestCardFactory.make(.init(id: "sv02-265", name: "Ordini del Capo", cardType: .trainer,
            setCode: "sv02", deckLimitID: "decklimit_trainer_boss's-orders", language: .appDefault))
        let giovanni = TestCardFactory.make(.init(id: "swsh2-189", name: "Ordini del Capo", cardType: .trainer,
            setCode: "swsh2", deckLimitID: "decklimit_trainer_boss's-orders-(giovanni)", language: .appDefault))
        let english = TestCardFactory.make(.init(id: "swsh2-189-en", name: "Boss's Orders", cardType: .trainer,
            setCode: "swsh2", deckLimitID: "decklimit_trainer_boss's-orders-(giovanni)", language: .english))
        let repository = InMemoryCardRepository(cards: [current, paldea, giovanni, english])

        for source in [current, giovanni] {
            let result = try await FindCatalogPrintingsUseCase().execute(for: source, in: repository)
            XCTAssertEqual(Set(result.map(\.id)), Set([current.id, paldea.id, giovanni.id]))
        }
    }

    func testProfessorOakHistoricalCardIsNotProfessorsResearch() async throws {
        let current = TestCardFactory.make(.init(id: "sv01-189", cardType: .trainer,
            deckLimitID: "decklimit_trainer_professor's-research"))
        let alternate = TestCardFactory.make(.init(id: "swsh1-178", cardType: .trainer,
            deckLimitID: "decklimit_trainer_professor's-research-(professor-magnolia)"))
        let different = TestCardFactory.make(.init(id: "ecard-149", cardType: .trainer,
            deckLimitID: "decklimit_trainer_professor-oak's-research"))
        let repository = InMemoryCardRepository(cards: [current, alternate, different])

        let result = try await FindCatalogPrintingsUseCase().execute(for: current, in: repository)
        XCTAssertEqual(Set(result.map(\.id)), Set([current.id, alternate.id]))
    }

    func testBasicEnergyAliasesDoNotMixTypesOrSpecialEnergy() async throws {
        let current = TestCardFactory.make(.init(id: "mee-003", cardType: .energy,
            deckLimitID: "decklimit_energy_basic-fire-energy", energyKind: .basic))
        let otherFire = TestCardFactory.make(.init(id: "sve-002", cardType: .energy,
            deckLimitID: "decklimit_energy_fire-energy", energyKind: .basic))
        let water = TestCardFactory.make(.init(id: "sve-003", cardType: .energy,
            deckLimitID: "decklimit_energy_water-energy", energyKind: .basic))
        let special = TestCardFactory.make(.init(id: "swsh3-174", cardType: .energy,
            deckLimitID: "decklimit_energy_heat-fire-energy", energyKind: .special))
        let repository = InMemoryCardRepository(cards: [current, otherFire, water, special])

        let result = try await FindCatalogPrintingsUseCase().execute(for: current, in: repository)
        XCTAssertEqual(Set(result.map(\.id)), Set([current.id, otherFire.id]))
    }

    func testExactPhysicalVariantsRemainAvailableWithoutCompleteGameplay() async throws {
        let current = TestCardFactory.make(.init(id: "a-1", setCode: "a"))
        let alternate = TestCardFactory.make(.init(id: "a-2", setCode: "a"))
        let otherSet = TestCardFactory.make(.init(id: "b-1", setCode: "b"))
        let repository = InMemoryCardRepository(cards: [current, alternate, otherSet])

        let result = try await FindCatalogPrintingsUseCase().execute(for: current, in: repository)
        XCTAssertEqual(Set(result.map(\.id)), Set([current.id, alternate.id]))
    }

    func testVerifiedMunkidoriCollectsPrismaticAndOtherSetsFromAnOlderCatalog() async throws {
        let flavor: CardRuleBlock = .textBox(.init(
            kind: "effect",
            text: "Munkidori keeps itself somewhere safe while it toys with its foes, using psychokinesis to induce intense dizziness."
        ))
        for language in [CardLanguage.appDefault, .english] {
            let legacyRules = language == .english ? [flavor] : []
            let oldTWM = pokemon("sv06", "095", family: "munkidori", knownResistance: nil,
                                 language: language, extraRules: legacyRules)
            let oldSFA = pokemon("sv06.5", "072", family: "munkidori", knownResistance: nil, language: language)
            let oldPRE = pokemon("sv08.5", "044", family: "munkidori", knownResistance: nil, language: language)
            let oldASC = pokemon("me02.5", "099", family: "munkidori", knownResistance: nil,
                                 language: language, extraRules: legacyRules)
            let different = pokemon("future", "010", family: "munkidori",
                                    attackText: "A different effect.", language: language)
            let known = [oldTWM, oldSFA, oldPRE, oldASC]
            let repository = InMemoryCardRepository(cards: known + [different])
            for card in known {
                let printings = try await FindCatalogPrintingsUseCase().execute(for: card, in: repository)
                XCTAssertEqual(Set(printings.map(\.id)), Set(known.map(\.id)))
            }
        }
    }

    func testVerifiedBudewCollectsPrismaticInBothLanguagesWithoutConfusingLegacyFlavorWithRules() async throws {
        func card(set: String, number: String, language: CardLanguage, extraRules: [CardRuleBlock] = []) -> PokemonCard {
            let id = "\(set)-\(number)_\(language.identifier)"
            let en = language == .english
            return PokemonCard(
                id: id, identity: CardIdentity(
                    variantID: id, functionalCardID: "different-for-\(set)", deckLimitID: "decklimit_pokemon_budew",
                    localizedNameKey: "budew"
                ), name: "Budew", cardType: .pokemon, language: language, setCode: set,
                regulationMark: "H",
                collectorNumber: CollectorNumber(full: number, numerator: number, denominator: "", numeric: Int(number)),
                sourceMetadata: CardSourceMetadata(provider: .tcgDex),
                images: CardImages(front: nil), pokemonDetails: PokemonDetails(
                    stage: en ? "Basic" : "Base", hp: 30, types: [.grass],
                    weakness: CardWeakness(types: [.fire], operatorSymbol: "×", amount: 2), retreatCost: 0
                ), rules: [.attack(CardAttack(
                    name: en ? "Itchy Pollen" : "Polline Urticante",
                    text: en ? "During your opponent's next turn, they can't play any Item cards from their hand."
                        : "Durante il suo prossimo turno, il tuo avversario non può giocare le carte Strumento che ha in mano.",
                    cost: [], damage: CardDamage(amount: 10, rawValue: "10")
                ))] + extraRules
            )
        }
        let flavor: CardRuleBlock = .textBox(.init(
            kind: "effect",
            text: "The pollen it releases contains poison. If this Pokémon is raised on clean water, the poison’s toxicity is increased."
        ))
        for language in [CardLanguage.appDefault, .english] {
            let pre = card(set: "sv08.5", number: "004", language: language)
            let legacyRules = language == .english ? [flavor] : []
            let asc = card(set: "me02.5", number: "016", language: language, extraRules: legacyRules)
            let ascAlt = card(set: "me02.5", number: "221", language: language, extraRules: legacyRules)
            let unknown = card(set: "future", number: "004", language: language)
            let repository = InMemoryCardRepository(cards: [pre, asc, ascAlt, unknown])
            for source in [pre, asc, ascAlt] {
                let printings = try await FindCatalogPrintingsUseCase().execute(for: source, in: repository)
                XCTAssertEqual(Set(printings.map(\.id)), [pre.id, asc.id, ascAlt.id])
            }
            let altered = card(set: "me02.5", number: "221", language: language,
                               extraRules: [.textBox(.init(kind: "effect", text: "Draw a card."))])
            XCTAssertFalse(PokemonReprintEquivalence.matches(pre, altered))
        }
    }

    func testVerifiedFezandipitiLegacyAndFreshPrintingsCoexist() async throws {
        let asc = pokemon("me02.5", "142", family: "fezandipiti-ex", knownResistance: nil)
        let ascAlt = pokemon("me02.5", "288", family: "fezandipiti-ex", knownResistance: [])
        let sfa = pokemon("sv06.5", "038", family: "fezandipiti-ex", knownResistance: nil)
        let sfaAlt = pokemon("sv06.5", "084", family: "fezandipiti-ex", knownResistance: [])
        let cards = [asc, ascAlt, sfa, sfaAlt]
        let repository = InMemoryCardRepository(cards: cards)
        let printings = try await FindCatalogPrintingsUseCase().execute(for: asc, in: repository)
        XCTAssertEqual(Set(printings.map(\.id)), Set(cards.map(\.id)))
    }

    func testSameNameDoesNotBypassAnyBattleFieldOrMissingEvidence() async throws {
        let current = pokemon("a", "001", from: "Dreepy", stage: "Stage 1")
        let positive = pokemon("b", "002", from: "Dreepy", stage: "Stage 1")
        let otherCards = [
            pokemon("a", "003", from: "Dreepy", stage: "Stage 1", hp: 140),
            pokemon("a", "004", from: "Other", stage: "Stage 1"),
            pokemon("b", "005", from: "Dreepy", stage: "Stage 2"),
            pokemon("b", "006", from: "Dreepy", stage: "Stage 1", attackText: "Different damage targets."),
            pokemon("b", "007", from: "Dreepy", stage: "Stage 1", abilityText: "Draw 3 cards."),
            pokemon("b", "008", from: "Dreepy", stage: "Stage 1", knownResistance: nil),
            pokemon("b", "009", from: "Dreepy", stage: "Stage 1", knownResistance: [
                CardWeakness(types: [.fighting], operatorSymbol: "-", amount: 30)
            ]),
            pokemon("b", "010", from: "Dreepy", stage: "Stage 1", cost: [.darkness]),
            pokemon("b", "011", from: "Dreepy", stage: "Stage 1", damage: "60×"),
            pokemon("b", "012", from: "Dreepy", stage: "Stage 1", retreat: 2),
            pokemon("b", "013", from: "Dreepy", stage: "Stage 1", type: .darkness),
            pokemon("b", "014", from: "Dreepy", stage: "Stage 1", weakness: .fighting),
            pokemon("b", "015", from: "Dreepy", stage: "Stage 1", language: .english)
        ]
        let repository = InMemoryCardRepository(cards: [current, positive] + otherCards)
        let printings = try await FindCatalogPrintingsUseCase().execute(for: current, in: repository)
        XCTAssertEqual(Set(printings.map(\.id)), [current.id, positive.id])
    }

    func testLegacyPokemonDetailsDecodesWithoutInventingResistance() throws {
        let json = Data(#"{"stage":"Basic","hp":110,"types":["psychic"]}"#.utf8)
        let old = try JSONDecoder().decode(PokemonDetails.self, from: json)
        XCTAssertNil(old.resistances)
        XCTAssertNil(old.evolvesFrom)
        let new = PokemonDetails(
            stage: "Stage 1", hp: 110, types: [.psychic], evolvesFrom: "Dreepy",
            resistances: [CardWeakness(types: [.fighting], operatorSymbol: "-", amount: 30)]
        )
        let decoded = try JSONDecoder().decode(PokemonDetails.self, from: JSONEncoder().encode(new))
        XCTAssertEqual(decoded.withDexIDs([885]).resistances, new.resistances)
        XCTAssertEqual(decoded.withDexIDs([885]).evolvesFrom, "Dreepy")
    }

    func testCharmanderRealReprintsAndDifferentPromosDoNotMix() async throws {
        let mew4 = charmander("sv03.5", "004")
        let mew168 = charmander("sv03.5", "168")
        let paf = charmander("sv04.5", "109")
        let promo44 = charmander("svp", "044")
        let promo47 = charmander("svp", "047")
        let repository = InMemoryCardRepository(cards: [mew4, mew168, paf, promo44, promo47])
        for card in [mew4, mew168, paf] {
            let printings = try await FindCatalogPrintingsUseCase().execute(for: card, in: repository)
            XCTAssertEqual(Set(printings.map(\.id)), [mew4.id, mew168.id, paf.id])
        }
        let printings44 = try await FindCatalogPrintingsUseCase().execute(for: promo44, in: repository)
        let printings47 = try await FindCatalogPrintingsUseCase().execute(for: promo47, in: repository)
        XCTAssertEqual(printings44.map(\.id), [promo44.id])
        XCTAssertEqual(printings47.map(\.id), [promo47.id])
    }

    func testCharmanderNeedsOwnGameplayLegalWitnessAndExplicitBanCannotBeRescued() {
        let mew = charmander("sv03.5", "004")
        let promo = charmander("svp", "044")
        let witness = charmander("future", "031", mark: "J")
        let unrelated = charmander("svp", "047", mark: "J")
        let withoutWitness = DeckPrintingLegality(format: .standard, catalog: [mew, promo, unrelated])
        XCTAssertFalse(withoutWitness.isLegal(mew))
        let catalog = [mew, promo, witness, unrelated]
        let index = DeckPrintingLegality(format: .standard, catalog: catalog)
        XCTAssertTrue(index.isLegal(mew))
        XCTAssertFalse(index.isLegal(promo))
        let bans = FormatBanList(entries: [.init(cardName: mew.name, setAbbreviation: mew.setAbbreviation)])
        let banned = DeckPrintingLegality(format: .standard, bans: bans, catalog: catalog)
        XCTAssertFalse(banned.isLegal(mew))

        let result = FilterCardsUseCase().execute(
            cards: [promo, mew], index: BuildCardSearchIndexUseCase().execute(cards: [promo, mew]),
            filter: CardFilter(query: "Charmander"), limit: 1
        ) { index.isLegal($0) }
        XCTAssertEqual(result?.cards.map(\.id), [mew.id])
    }

    func testOwnershipAllocatesDistinctPrintingOnceAndDoesNotMaskOtherCharmanderGap() {
        let mew = charmander("sv03.5", "004")
        let paf = charmander("sv04.5", "109")
        let promo = charmander("svp", "047")
        let cards = [mew, paf, promo]
        let catalog = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
        let rows = [mew, promo].map { card in
            DeckCard(variantID: card.id, functionalCardID: card.identity.functionalCardID,
                     deckLimitID: card.identity.deckLimitID, section: .pokemon, quantity: 1)
        }
        let deck = Deck(name: "Different Charmander", cards: rows)
        let owns = [CardOwnership(variantID: paf.id, copiesByLanguage: ["it-IT": 2, "en-US": 2]),
                    CardOwnership(variantID: paf.id, copiesCount: 1)]
        let legality = DeckPrintingLegality(format: .expanded, catalog: cards)
        let alternatives = FindOwnedAlternativePrintingsUseCase().execute(
            deck: deck, ownerships: owns, cardsByVariantID: catalog, legality: legality
        )
        XCTAssertEqual(alternatives.map(\.deckCardID), [rows[0].id])
        XCTAssertEqual(alternatives.first?.alternatives.first?.ownedCopies, 4)
        let gap = AnalyzeDeckGapUseCase().execute(
            deck: deck, ownerships: owns, cardsByVariantID: catalog, legality: legality
        )
        XCTAssertEqual(gap.totalAvailable, 1)
        XCTAssertEqual(gap.gaps.first?.missing, 1)
    }

    private func charmander(_ set: String, _ number: String, mark: String = "G") -> PokemonCard {
        let id = "\(set)-\(number)_it-IT"
        let moves: [CardAttack]
        if number == "044" {
            moves = [CardAttack(name: "Heat Tackle", text: "This Pokémon also does 10 damage to itself.",
                                cost: [.fire], damage: CardDamage(amount: 30, rawValue: nil))]
        } else if number == "047" {
            moves = [CardAttack(name: "Ember", text: "Discard an Energy from this Pokémon.",
                                cost: [.fire, .fire], damage: CardDamage(amount: 40, rawValue: nil))]
        } else {
            moves = [
                CardAttack(name: "Blazing Destruction", text: "Discard a Stadium in play.", cost: [.fire]),
                CardAttack(name: "Steady Firebreathing", cost: [.fire, .fire], damage: CardDamage(amount: 30, rawValue: nil))
            ]
        }
        return PokemonCard(
            id: id, identity: CardIdentity(
                variantID: id, functionalCardID: "tcgdex_func_charmander", deckLimitID: "decklimit_pokemon_charmander",
                localizedNameKey: "charmander"
            ),
            name: "Charmander", cardType: .pokemon, language: .appDefault,
            setCode: set, setAbbreviation: set, regulationMark: mark,
            collectorNumber: CollectorNumber(full: number, numerator: number, denominator: "", numeric: Int(number)),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil),
            pokemonDetails: PokemonDetails(
                stage: "Basic", hp: number == "044" ? 60 : 70, types: [.fire],
                weakness: CardWeakness(types: [.water], operatorSymbol: "×", amount: 2), retreatCost: 1,
                resistances: set == "future" ? [] : nil
            ),
            rules: moves.map(CardRuleBlock.attack)
        )
    }

    func testOlderTrainerOrSpecialEnergyRequiresMatchingCurrentRules() {
        func card(id: String, mark: String, text: String?, type: CardType) -> PokemonCard {
            PokemonCard(
                id: id, identity: CardIdentity(
                    variantID: id, functionalCardID: "effect-fixture", deckLimitID: "effect-fixture",
                    localizedNameKey: "fixture"
                ), name: "Fixture", cardType: type, language: .english, setCode: id,
                regulationMark: mark, collectorNumber: CollectorNumber(
                    full: "001", numerator: "001", denominator: "010", numeric: 1
                ),
                sourceMetadata: CardSourceMetadata(provider: .tcgDex),
                images: CardImages(front: nil), trainerDetails: .init(subtype: .supporter),
                energyDetails: .init(kind: .special),
                rules: text.map { [.textBox(.init(kind: "effect", text: $0))] } ?? []
            )
        }
        for type in [CardType.trainer, .energy] {
            let recent = card(id: "recent", mark: "H", text: "Draw  2 cards.", type: type)
            let legality = DeckPrintingLegality(format: .standard, catalog: [recent])
            XCTAssertTrue(legality.isLegal(card(id: "matching", mark: "G", text: "Draw 2 cards.", type: type)))
            XCTAssertFalse(legality.isLegal(card(id: "different", mark: "G", text: "Draw 3 cards.", type: type)))
            XCTAssertFalse(legality.isLegal(card(id: "unknown", mark: "G", text: nil, type: type)))
        }
    }

    private func pokemon(
        _ set: String, _ number: String, family: String = "fixture",
        from: String? = nil, stage: String = "Basic", hp: Int = 110,
        attackText: String = "The defending Pokémon is Confused.", abilityText: String = "Draw 2 cards.",
        knownResistance: [CardWeakness]? = [], cost: [EnergyType] = [.psychic], damage: String = "60",
        retreat: Int = 1, type: EnergyType = .psychic, weakness: EnergyType = .darkness,
        language: CardLanguage = .appDefault, extraRules: [CardRuleBlock] = []
    ) -> PokemonCard {
        let id = "\(set)-\(number)_\(language.identifier)"
        return PokemonCard(
            id: id, identity: CardIdentity(
                variantID: id, functionalCardID: "different-for-\(set)", deckLimitID: "decklimit_pokemon_\(family)",
                localizedNameKey: family
            ),
            name: family, cardType: .pokemon, language: language, setCode: set,
            regulationMark: set == "b" ? "J" : "H",
            collectorNumber: CollectorNumber(full: "\(number)/100", numerator: number, denominator: "100", numeric: Int(number)),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil),
            pokemonDetails: PokemonDetails(
                stage: stage, hp: hp, types: [type],
                weakness: CardWeakness(types: [weakness], operatorSymbol: "×", amount: 2), retreatCost: retreat,
                evolvesFrom: from, resistances: knownResistance
            ),
            rules: [
                .attack(CardAttack(name: "Mind Bend", text: attackText, cost: cost,
                                   damage: CardDamage(amount: Int(damage), rawValue: damage))),
                .ability(CardAbility(name: "Adrena-Brain", text: abilityText))
            ] + extraRules
        )
    }
}
