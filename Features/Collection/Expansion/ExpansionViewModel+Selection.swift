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
        ownershipFilter = .all
        applyFilters()
    }

    func enterSelectionMode() {
        isSelectionModeEnabled = true
    }

    func exitSelectionMode() {
        isSelectionModeEnabled = false
        selectedSlotIDs = []
        selectedSlotsByID = [:]
        endDragSelection()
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

    // MARK: - Photos-style drag selection

    /// Starts a drag-select session anchored at `slotID`. Like Apple
    /// Photos, dragging from an unselected cell selects the swept
    /// range; dragging from a selected cell deselects it. The
    /// selection at drag start is the base every update recomputes
    /// from, so sweeping back shrinks the range instead of toggling.
    func beginDragSelection(slotID: String) {
        guard isSelectionModeEnabled, dragSelectionAnchorID == nil else {
            return
        }
        dragSelectionAnchorID = slotID
        dragSelectionBaseIDs = selectedSlotIDs
        dragSelectionBaseSlotsByID = selectedSlotsByID
        dragSelectionSelects = !selectedSlotIDs.contains(slotID)
        // Order/index/slot caches are built once per drag: recomputing
        // them from `filteredSlots` on every touch move made each
        // update O(set size) plus a full selection rebuild.
        dragSelectionOrderedIDs = filteredSlots.map(\.id)
        dragSelectionIndexByID = Dictionary(
            dragSelectionOrderedIDs.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first }
        )
        dragSelectionSlotsByID = Dictionary(
            filteredSlots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
        )
        dragSelectionCurrentID = nil
        updateDragSelection(toSlotID: slotID)
    }

    func updateDragSelection(toSlotID slotID: String) {
        guard let anchorID = dragSelectionAnchorID,
              slotID != dragSelectionCurrentID,
              let anchor = dragSelectionIndexByID[anchorID],
              let current = dragSelectionIndexByID[slotID] else {
            return
        }
        dragSelectionCurrentID = slotID
        let rangeIDs = Set(dragSelectionOrderedIDs[min(anchor, current)...max(anchor, current)])
        let newIDs = dragSelectionSelects
            ? dragSelectionBaseIDs.union(rangeIDs)
            : dragSelectionBaseIDs.subtracting(rangeIDs)
        guard newIDs != selectedSlotIDs else {
            return
        }
        selectedSlotIDs = newIDs
        selectedSlotsByID = dragSelectionBaseSlotsByID
        if dragSelectionSelects {
            for id in rangeIDs {
                selectedSlotsByID[id] = dragSelectionSlotsByID[id]
            }
        } else {
            for id in rangeIDs {
                selectedSlotsByID.removeValue(forKey: id)
            }
        }
    }

    func endDragSelection() {
        dragSelectionAnchorID = nil
        dragSelectionBaseIDs = []
        dragSelectionBaseSlotsByID = [:]
        dragSelectionSelects = true
        dragSelectionOrderedIDs = []
        dragSelectionIndexByID = [:]
        dragSelectionSlotsByID = [:]
        dragSelectionCurrentID = nil
    }
}

/// Pure range math for drag selection, kept separate for tests.
enum ExpansionDragSelection {
    static func rangeIDs(
        orderedIDs: [String],
        anchorID: String,
        currentID: String
    ) -> Set<String> {
        guard let anchor = orderedIDs.firstIndex(of: anchorID),
              let current = orderedIDs.firstIndex(of: currentID) else {
            return []
        }
        let bounds = min(anchor, current)...max(anchor, current)
        return Set(orderedIDs[bounds])
    }
}
