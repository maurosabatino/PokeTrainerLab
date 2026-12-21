import PokeTrainerLabDomain

extension ExpansionViewModel {
    var canQuickEdit: Bool { cardOwnershipRepository != nil }
    var quickEditLanguage: CardLanguage { ownedLanguageFilter ?? set.language }

    func relevance(for card: PokemonCard) -> CompetitiveRelevance? {
        relevanceByDeckLimitID[card.identity.deckLimitID]
    }

    func rebuildBinderSlots() {
        binderSlots = ExpansionSlotSorter.sort(
            buildCollectionSlotsUseCase.execute(cards: allCards), mode: .collectorNumber
        )
    }

    nonisolated static func regularSlotIdentity(_ card: PokemonCard) -> CollectionSlotIdentity {
        CollectionSlotIdentity(
            setCode: card.setCode, collectorNumber: card.collectorNumber.full,
            functionalCardID: card.identity.functionalCardID
        )
    }

    nonisolated static func separateSlot(_ slot: CardCollectionSlot) -> [CardCollectionSlot] {
        slot.variants.map { card in
            CardCollectionSlot(
                identity: CollectionSlotIdentity(
                    setCode: slot.identity.setCode, collectorNumber: slot.identity.collectorNumber,
                    functionalCardID: card.identity.variantID
                ),
                representativeCard: card, variants: [card]
            )
        }
    }

    func quickEditCount(for card: PokemonCard) -> Int {
        ownershipsByVariantID[card.id]?.copies(in: quickEditLanguage, catalogLanguage: set.language) ?? 0
    }

    func quickEditOwnership(_ card: PokemonCard, delta: Int) async {
        guard !isQuickEditing, !isApplyingBulkOwnership, !isDownloadingCards, [-1, 1].contains(delta),
              let repository = cardOwnershipRepository else { return }
        let language = quickEditLanguage
        advanceOwnershipRevision()
        isQuickEditing = true
        quickEditError = nil
        defer { isQuickEditing = false }
        do {
            let previous = try await repository.ownership(for: card.id) ?? CardOwnership(variantID: card.id)
            guard delta < 0 || previous.copiesCount < Int.max,
                  delta > 0 || previous.copies(in: language, catalogLanguage: set.language) > 0 else { return }
            var updated = previous.applying(delta: delta, language: language, catalogLanguage: set.language)
            updated.updatedAt = nil
            if updated.isOwned {
                try await repository.save(updated)
                ownershipsByVariantID[card.id] = updated
            } else {
                try await repository.deleteOwnership(for: card.id)
                ownershipsByVariantID[card.id] = nil
            }
            rebuildExpansionOwnershipSummary()
            applyFilters()
            if delta < 0 {
                await trimQuickEditPlacements(variantID: card.id, owned: updated.copiesCount)
            }
        } catch {
            logger?.error("Failed quick ownership edit in set \(set.code): \(error)")
            quickEditError = L10n.Collection.Expansion.updateError
        }
    }

    private func trimQuickEditPlacements(variantID: String, owned: Int) async {
        guard let deepRepository else { return }
        do {
            let placements = try await deepRepository.placements().filter { $0.variantID == variantID }
            let trimmed = deepUseCase.trimmedToOwned(placements: placements, variantID: variantID, ownedCopies: owned)
            if trimmed != placements {
                try await deepRepository.savePlacements(trimmed, for: variantID)
            }
        } catch {
            logger?.warning("Placement trim after quick ownership edit failed: \(error)")
        }
    }
}
