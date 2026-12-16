import Foundation
import PokeTrainerLabDomain

/// Pure slot ordering for the expansion grid, extracted from
/// `ExpansionViewModel` so the ViewModel only owns state and actions.
enum ExpansionSlotSorter {
    static func sort(_ slots: [CardCollectionSlot], mode: ExpansionSortMode) -> [CardCollectionSlot] {
        switch mode {
        case .collectorNumber:
            slots.sorted { lhs, rhs in
                collectorSortValue(lhs) < collectorSortValue(rhs)
            }

        case .name:
            slots.sorted { lhs, rhs in
                lhs.representativeCard.name.localizedCaseInsensitiveCompare(
                    rhs.representativeCard.name
                ) == .orderedAscending
            }

        case .cardType:
            slots.sorted { lhs, rhs in
                if lhs.representativeCard.cardType == rhs.representativeCard.cardType {
                    return collectorSortValue(lhs) < collectorSortValue(rhs)
                }

                return lhs.representativeCard.cardType.sortPriority < rhs.representativeCard.cardType.sortPriority
            }
        }
    }

    private static func collectorSortValue(_ slot: CardCollectionSlot) -> Int {
        slot.representativeCard.collectorNumber.numeric ?? Int.max
    }
}
