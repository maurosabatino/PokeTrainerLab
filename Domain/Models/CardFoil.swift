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

    var sortPriority: Int {
        if isReverse { return 10 }
        if isEtched { return 20 }
        if isRainbow { return 30 }
        if isAceFoil { return 40 }
        return 50
    }
}
