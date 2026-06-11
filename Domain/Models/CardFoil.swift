import Foundation

struct CardFoil: Hashable {
    let type: String
    let mask: String?

    var normalizedType: String {
        type.normalizedForSearch
    }

    var normalizedMask: String? {
        mask?.normalizedForSearch
    }

    var isFoil: Bool {
        true
    }

    var isReverse: Bool {
        normalizedMask == "reverse"
    }

    var isEtched: Bool {
        normalizedMask == "etched"
    }

    var isRainbow: Bool {
        normalizedType.contains("rainbow")
    }

    var isAceFoil: Bool {
        normalizedType == "ace_foil"
    }
}
