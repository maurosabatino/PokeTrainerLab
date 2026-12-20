import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

// MARK: - EnergyType

extension EnergyType {
    var italianName: String {
        switch self {
        case .grass: "Erba"
        case .fire: "Fuoco"
        case .water: "Acqua"
        case .lightning: "Tuono"
        case .psychic: "Psiche"
        case .fighting: "Lotta"
        case .darkness: "Buio"
        case .metal: "Metallo"
        case .dragon: "Drago"
        case .colorless: "Incolore"
        case .unknown: "?"
        }
    }

    var energyColor: Color {
        switch self {
        case .grass: PTLColors.energyGrass
        case .fire: PTLColors.energyFire
        case .water: PTLColors.energyWater
        case .lightning: PTLColors.energyLightning
        case .psychic: PTLColors.energyPsychic
        case .fighting: PTLColors.energyFighting
        case .darkness: PTLColors.energyDarkness
        case .metal: PTLColors.energyMetal
        case .colorless: PTLColors.energyColorless
        case .dragon: PTLColors.energyDragon
        case .unknown: Color.secondary
        }
    }

    var energyLetter: String {
        switch self {
        case .grass: "E"
        case .fire: "F"
        case .water: "A"
        case .lightning: "T"
        case .psychic: "P"
        case .fighting: "L"
        case .darkness: "B"
        case .metal: "M"
        case .dragon: "D"
        case .colorless: "N"
        case .unknown: "?"
        }
    }

    private var needsDarkLabel: Bool {
        self == .colorless || self == .lightning || self == .metal
    }

    var energyLabelColor: Color {
        needsDarkLabel ? PTLColors.energyLabelDark : PTLColors.overlayText
    }
}

// MARK: - CardType

extension CardType {
    var italianName: String {
        switch self {
        case .pokemon: "Pokémon"
        case .trainer: "Allenatore"
        case .energy: "Energia"
        case .unknown: "Carta"
        }
    }
}

// MARK: - CardRarity

extension CardRarity {
    var italianName: String {
        switch designation.uppercased() {
        case "COMMON": "Comune"
        case "UNCOMMON": "Non Comune"
        case "RARE": "Rara"
        case "RARE_HOLO": "Rara Olo."
        case "DOUBLE_RARE": "Doppio Rara"
        case "FULL_ART_RARE": "Arte Piena"
        case "ILLUSTRATION_RARE": "Illus. Rara"
        case "SPECIAL_ILLUSTRATION_RARE": "Illus. Spec. Rara"
        case "HYPER_RARE": "Iper Rara"
        case "ULTRA_RARE": "Ultra Rara"
        case "LEGENDARY": "Leggendaria"
        case "PROMO": "Promo"
        case "ACE_SPEC_RARE": "ACE SPEC"
        case "SHINY_RARE": "Shiny Rara"
        case "SHINY_ULTRA_RARE": "Shiny Ultra Rara"
        case "AMAZING_RARE": "Rara Stupenda"
        case "RADIANT_RARE": "Rara Radiant"
        case "TRAINER_GALLERY_RARE_HOLO": "Gallery Rara"
        // Italian catalog designations and 30th Celebration rarities:
        // without these the stats breakdown showed raw keys such as
        // COMUNE / PIKACHU_RARE / RGB_RARE.
        case "COMUNE": "Comune"
        case "NON_COMUNE": "Non Comune"
        case "RARA": "Rara"
        case "RARA_OLO", "RARA_OLOGRAFICA": "Rara Olo."
        case "RARA_DOPPIA": "Doppio Rara"
        case "RARA_ILLUSTRAZIONE": "Illus. Rara"
        case "RARA_ILLUSTRAZIONE_SPECIALE": "Illus. Spec. Rara"
        case "RARA_ULTRA": "Ultra Rara"
        case "RARA_IPER": "Iper Rara"
        case "PIKACHU_RARE": "Rara Pikachu"
        case "RGB_RARE": "Rara RGB"
        case "FUTURISTIC_RARE": "Rara Futuristica"
        default:
            // Never surface a raw SCREAMING_SNAKE key in the UI.
            designation
                .replacingOccurrences(of: "_", with: " ")
                .localizedCapitalized
        }
    }
}

// MARK: - CardFoil

extension CardFoil {
    var italianTypeName: String {
        if isEtched { return "Etched" }
        if isReverse { return "Reverse Holo" }
        switch normalizedType {
        case "holo", "holo_rare", "holo_rare_v", "holo_rare_vmax", "holo_rare_vstar":
            return "Olografica"
        case "basic_holo":
            return "Holo Base"
        case "ace_foil":
            return "ACE SPEC"
        case "full_art", "full_art_rare":
            return "Arte Piena"
        case "special_full_art":
            return "Arte Piena Spec."
        case "radiant_holo":
            return "Radiant Holo"
        case "shiny":
            return "Shiny"
        case "stamped":
            return "Stampata"
        default:
            return type.replacingOccurrences(of: "_", with: " ").localizedCapitalized
        }
    }
}

// MARK: - PokemonDetails

extension PokemonDetails {
    var italianStage: String? {
        guard let stage else { return stageText }
        switch stage.uppercased() {
        case "BASIC": return "Base"
        case "STAGE1", "STAGE 1", "STAGE_1": return "Stadio 1"
        case "STAGE2", "STAGE 2", "STAGE_2": return "Stadio 2"
        case "V": return "V"
        case "VMAX": return "VMAX"
        case "VSTAR": return "VSTAR"
        case "GX": return "GX"
        case "EX": return "ex"
        case "MEGA": return "Mega"
        case "RESTORED": return "Ricostruito"
        case "RADIANT": return "Radiant"
        case "PRISM_STAR": return "Prisma Stella"
        default: return stageText ?? stage
        }
    }
}

// MARK: - EnergyCircle

struct EnergyCircle: View {
    let type: EnergyType
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            Circle()
                .fill(type.energyColor)

            Text(type.energyLetter)
                .font(.system(size: size * 0.48, weight: .black, design: .rounded))
                .foregroundStyle(type.energyLabelColor)
        }
        .frame(width: size, height: size)
    }
}
