import Foundation
import PokeTrainerLabDomain

/// Filter and bulk-selection actions for `ExpansionViewModel`, split into
/// their own file so the main type body stays focused on loading and state.
/// The two selection state properties stay internal-writable for this extension.
extension ExpansionViewModel {
    func selectDisplayMode(_ mode: CollectionDisplayMode) {
        displayMode = mode
    }

    func selectSortMode(_ mode: ExpansionSortMode) {
        sortMode = mode
    }

    func selectCardType(_ cardType: CardType?) {
        selectedCardType = cardType
    }

    func toggleTag(_ tag: CompetitiveTag) {
        if selectedTags.contains(tag) {
            selectedTags.remove(tag)
        } else {
            selectedTags.insert(tag)
        }
    }

    func setCompetitiveOnly(_ enabled: Bool) {
        competitiveOnly = enabled
    }

    func resetFilters() {
        searchText = ""
        selectedCardType = nil
        selectedTags = []
        competitiveOnly = false
        applyFilters()
    }

    func enterSelectionMode() {
        isSelectionModeEnabled = true
    }

    func exitSelectionMode() {
        isSelectionModeEnabled = false
        selectedSlotIDs = []
        selectedSlotsByID = [:]
    }

    var allVisibleSelected: Bool {
        !filteredSlots.isEmpty
            && filteredSlots.allSatisfy { selectedSlotIDs.contains($0.id) }
    }

    func selectAllVisible() {
        for slot in filteredSlots {
            selectedSlotsByID[slot.id] = slot
        }
        selectedSlotIDs.formUnion(filteredSlots.map(\.id))
    }

    func deselectAll() {
        selectedSlotIDs = []
        selectedSlotsByID = [:]
    }

    func toggleSelection(slotID: String) {
        guard isSelectionModeEnabled else {
            return
        }

        if selectedSlotIDs.contains(slotID) {
            selectedSlotIDs.remove(slotID)
            selectedSlotsByID.removeValue(forKey: slotID)
        } else {
            selectedSlotIDs.insert(slotID)
            if let slot = filteredSlots.first(where: { $0.id == slotID }) {
                selectedSlotsByID[slotID] = slot
            }
        }
    }
}
