import Foundation

/// Shared mapping of verified material families onto the original Metal shaders.
enum CardOpticalProfile {
    /// Original Metal approximations of distinct optical families, not
    /// shader binaries or code extracted from the game.
    static func mode(_ profile: String, patterned: Bool) -> Float {
        if profile == "FlatSilver" && patterned { return 6 }
        return switch profile {
        case "FlatSilver", "Tinsel": 0
        case "SvHolo", "SwHolo": 1
        case "Rainbow", "SvUltra", "SvUltraScodix", "RadiantHolo", "SwSecret", "PikachuFoil": 2
        case "Cosmos", "Celebrations": 3
        case "SunPillar", "SunBeam", "AngledPillars": 4
        case "ClassicFoil": 5
        default: 1
        }
    }

}
