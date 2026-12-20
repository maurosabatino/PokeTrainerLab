import Foundation

/// English/romaji display names for Japanese-catalog sets.
///
/// TCGDex `ja` ships only the Japanese set name, which is unreadable
/// for the app's Italian-first collector. This static map covers the
/// SV/S/SM/M eras in full plus the main XY/BW/LEGEND/PCG/ADV/e/VS/
/// neo/PMCG sets (about 150 of the ~184 `ja` sets verified
/// 2026-12-20; the `CS*` duplicate placeholders and a few starter/
/// promo oddities are intentionally unmapped). Unmapped sets fall
/// back to `code · Japanese name`, never to an invented translation.
/// Lookup is a single dictionary hit, only for Japanese cells.
public enum JapaneseSetNames {
    public static func englishName(forSetCode code: String) -> String? {
        names[code.uppercased()]
    }

    public static func englishSeriesName(forSeriesID id: String) -> String? {
        seriesNames[id.uppercased()]
    }

    private static let seriesNames: [String: String] = [
        "PMCG": "Pokémon Card Game", "NEO": "Neo", "VS": "VS", "WEB": "web",
        "E": "Pokémon Card e", "ADV": "ADV", "PCG": "PCG", "L": "LEGEND",
        "BW": "Black & White", "XY": "XY", "XYB": "XY BREAK",
        "SM": "Sun & Moon", "S": "Sword & Shield", "M": "Mega Evolution",
        "SV": "Scarlet & Violet"
    ]

    private static let names: [String: String] = [
        // Mega Evolution (M)
        "M1L": "Mega Brave", "M1S": "Mega Symphonia", "M2": "Inferno X",
        "M2A": "MEGA Dream ex", "M3": "Nihil Zero", "M4": "Ninja Spinner",
        "M5": "Abyss Eye", "M6": "Storm Emeralda", "M6A": "30th Celebration",
        "M-P": "Mega Promo", "MBG": "Starter Set MEGA: Mega Gengar ex",
        "MC": "Start Deck 100 Battle Collection",
        "MF": "30th Celebration Premium Deck: Espeon & Umbreon",
        // Scarlet & Violet (SV)
        "SV1S": "Scarlet ex", "SV1V": "Violet ex", "SV1A": "Triplet Beat",
        "SV2D": "Clay Burst", "SV2P": "Snow Hazard", "SV2A": "Pokémon Card 151",
        "SV3": "Ruler of the Black Flame", "SV3A": "Raging Surf",
        "SV4K": "Ancient Roar", "SV4M": "Future Flash", "SV4A": "Shiny Treasure ex",
        "SV5K": "Wild Force", "SV5M": "Cyber Judge", "SV5A": "Crimson Haze",
        "SV6": "Mask of Change", "SV6A": "Night Wanderer",
        "SV7": "Stellar Miracle", "SV7A": "Paradise Dragona",
        "SV8": "Super Electric Breaker", "SV8A": "Terastal Festival ex",
        "SV9": "Battle Partners", "SV9A": "Heat Wave Arena",
        "SV10": "Glory of Team Rocket", "SV11B": "Black Bolt", "SV11W": "White Flare",
        "SV-P": "Scarlet & Violet Promo", "SVK": "Deck Build Box: Stellar Miracle",
        "SVLS": "Starter Set Terastal Stellar: Ceruledge ex",
        "SVLN": "Starter Set Terastal Stellar: Sylveon ex",
        "WCS23": "Worlds 2023 Yokohama Deck: Pikachu",
        // Sword & Shield (S)
        "S1H": "Shield", "S1W": "Sword", "S1A": "VMAX Rising",
        "S2": "Rebellion Crash", "S2A": "Explosive Walker", "S3": "Infinity Zone",
        "S3A": "Legendary Heartbeat", "S4": "Astonishing Volt Tackle",
        "S4A": "Shiny Star V", "S5I": "Single Strike Master",
        "S5R": "Rapid Strike Master", "S5A": "Matchless Fighters",
        "S6H": "Silver Lance", "S6K": "Jet-Black Spirit", "S6A": "Eevee Heroes",
        "S7D": "Skyscraping Perfection", "S7R": "Blue Sky Stream",
        "S8": "Fusion Arts", "S8A": "25th Anniversary Collection",
        "S8B": "VMAX Climax", "S9": "Star Birth", "S9A": "Battle Region",
        "S10D": "Time Gazer", "S10P": "Space Juggler", "S10A": "Dark Phantasma",
        "S10B": "Pokémon GO", "S11": "Lost Abyss", "S11A": "Incandescent Arcana",
        "S12": "Paradigm Trigger", "S12A": "VSTAR Universe",
        // Sun & Moon (SM)
        "SM0": "Pikachu and New Friends", "SM1S": "Collection Sun",
        "SM1M": "Collection Moon", "SM1+": "Sun & Moon", "SM1P": "Sun & Moon",
        "SM2K": "Islands Await You", "SM2L": "Alolan Moonlight",
        "SM2+": "Beyond a New Trial", "SM2P": "Beyond a New Trial",
        "SM3H": "Did You See the Fighting Rainbow?", "SM3N": "Darkness Consuming Light",
        "SM3P": "Shining Legends", "SM4A": "Ultradimensional Beasts",
        "SM4S": "Awakened Heroes", "SM4+": "GX Battle Boost", "SM4P": "GX Battle Boost",
        "SM5M": "Ultra Moon", "SM5S": "Ultra Sun", "SM5+": "Ultra Force",
        "SM5P": "Ultra Force", "SM6": "Forbidden Light", "SM6A": "Dragon Storm",
        "SM6B": "Champion Road", "SM7": "Sky-Splitting Charisma",
        "SM7A": "Thunderclap Spark", "SM7B": "Fairy Rise",
        "SM8": "Super-Burst Impact", "SM8A": "Dark Order", "SM8B": "GX Ultra Shiny",
        "SM9": "Tag Bolt", "SM9A": "Night Unison", "SM9B": "Full Metal Wall",
        "SM10": "Double Blaze", "SM10A": "GG End", "SM10B": "Sky Legend",
        "SMP2": "Detective Pikachu", "SM11": "Miracle Twin",
        "SM11A": "Remix Bout", "SM11B": "Dream League", "SM12": "Alter Genesis",
        "SM12A": "TAG TEAM GX All Stars",
        // XY / BW
        "XY1A": "Collection X", "XY1B": "Collection Y", "XY2": "Wild Blaze",
        "XY3": "Rising Fist", "XY4": "Phantom Gate", "XY5A": "Gaia Volcano",
        "XY5B": "Tidal Storm", "CP1": "Magma Gang vs Aqua Gang: Double Crisis",
        "XY6": "Emerald Break", "XY7": "Bandit Ring", "CP2": "Legendary Shine Collection",
        "XY8A": "Blue Shock", "XY8B": "Red Flash", "XY9": "Rage of the Broken Heavens",
        "CP3": "PokéKyun Collection", "XY10": "Awakening Psychic King",
        "CP4": "Premium Champion Pack EX × M × BREAK",
        "XY11A": "Fever-Burst Fighter", "XY11B": "Cruel Traitor",
        "CP6": "20th Anniversary Expansion Pack",
        "BW1A": "Black Collection", "BW1B": "White Collection",
        "BW2": "Red Collection", "BW3A": "Psycho Drive", "BW3B": "Hail Blizzard",
        "BW4": "Dark Rush", "DS": "Dragon Selection", "BW5A": "Ryūzu Blast",
        "BW5B": "Ryūno Blade", "BW6A": "Freeze Bolt", "BW6B": "Cold Flare",
        "BW7": "Plasma Gale", "BW8A": "Spiral Force", "BW8B": "Thunder Knuckle",
        "SC": "Shiny Collection", "BW9": "Megalo Cannon", "EBB": "EX Battle Boost",
        // LEGEND / PCG / ADV / e / VS / web / neo / PMCG
        "L1A": "HeartGold Collection", "L1B": "SoulSilver Collection",
        "L2": "Reviving Legends", "LL": "Lost Link", "L3": "Clash at the Summit",
        "PCG1": "Flight of Legends", "PCG2": "Clash of the Blue Sky",
        "PCG3": "Rocket Gang Strikes Back", "PCG4": "Golden Sky, Silvery Ocean",
        "PCG5": "Mirage Forest", "PCG6": "Holon Research Tower",
        "PCG7": "Holon Phantom", "PCG8": "Miracle Crystal",
        "PCG9": "Bonds to the End of Time", "PCG10": "World Champions Pack",
        "ADV1": "Expansion Pack", "ADV2": "Desert Miracle",
        "ADV3": "Rulers of the Heavens", "ADV4": "Magma vs Aqua: Two Ambitions",
        "ADV5": "Undone Seal",
        "E1": "Base Expansion Pack", "E2": "Town on No Map",
        "E3": "Wind from the Sea", "E4": "Split Earth", "E5": "Mysterious Mountains",
        "VS1": "Pokémon Card VS", "WEB1": "Pokémon Card web",
        "NEO1": "Gold, Silver, to a New World...", "NEO2": "Crossing the Ruins...",
        "NEO3": "Awakening Legends", "NEO4": "Darkness, and to Light...",
        "PMCG1": "Expansion Pack", "PMCG2": "Pokémon Jungle",
        "PMCG3": "Mystery of the Fossils", "PMCG4": "Team Rocket",
        "PMCG5": "Leaders' Stadium", "PMCG6": "Challenge from the Darkness"
    ]
}

public extension CardSet {
    /// Primary readable name: English/romaji for Japanese sets when
    /// mapped, otherwise the catalog name. International sets are
    /// untouched (Italian-first default).
    var displayName: String {
        guard language == .japanese else { return name }
        return JapaneseSetNames.englishName(forSetCode: code) ?? "\(code) · \(name)"
    }

    /// Original Japanese name, shown secondary under `displayName`;
    /// nil for international sets or when it would duplicate it.
    var secondaryName: String? {
        guard language == .japanese, displayName != name else { return nil }
        return name
    }
}

public extension Series {
    /// English series name for a Japanese-catalog series id
    /// (`SV` -> Scarlet & Violet); nil when not a JP series id.
    var japaneseEnglishName: String? {
        JapaneseSetNames.englishSeriesName(forSeriesID: id)
    }
}
