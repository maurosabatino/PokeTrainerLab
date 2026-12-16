import Foundation
import PokeTrainerLabDomain

struct DataQualityValidator {
    func validate(
        snapshot: DataQualitySnapshot,
        databasePath: String,
        scope: DataQualityScope,
        generatedAt: Date = Date()
    ) -> DataQualityReport {
        var issues: [DataQualityIssue] = []
        let setKeys = Set(snapshot.sets.map { "\($0.code)|\($0.language)" })
        let variantGroups = Dictionary(grouping: snapshot.cards, by: { "\($0.variantID)|\($0.language)" })
        let fallbackAnalysis = buildLanguageFallbackAnalysis(snapshot: snapshot)
        let localizedMissingRuleIDs = Set(snapshot.cards.filter {
            $0.language == fallbackAnalysis.primaryLanguage && $0.hasEmptyRules
        }.map(\.variantID))

        for set in snapshot.sets {
            appendRequiredSetIssues(set, to: &issues)
        }
        for card in snapshot.cards {
            appendRequiredCardIssues(card, setKeys: setKeys, to: &issues)
            appendCardWarnings(card, localizedMissingRuleIDs: localizedMissingRuleIDs, to: &issues)
        }
        appendLanguageFallbackIssues(analysis: fallbackAnalysis, snapshot: snapshot, to: &issues)
        for (key, cards) in variantGroups where !key.hasPrefix("|") && cards.count > 1 {
            issues.append(DataQualityIssue(
                severity: .error,
                code: "duplicate_variant_id",
                message: "Duplicate variantID in the same language: \(cards.first?.variantID ?? "")",
                entity: "pokemon_card",
                entityID: cards.first?.variantID
            ))
        }
        for ownership in snapshot.ownerships where ownership.copiesCount < 0 {
            issues.append(DataQualityIssue(
                severity: .error,
                code: "negative_ownership",
                message: "Ownership row has negative copies_count.",
                entity: "card_ownership",
                entityID: ownership.variantID
            ))
        }

        let summary = buildSummary(snapshot: snapshot, duplicateVariantIDCount: duplicateVariantIDCount(variantGroups))
        return DataQualityReport(
            databasePath: databasePath,
            generatedAt: generatedAt,
            scope: scope,
            summary: summary,
            languageFallbackAnalysis: fallbackAnalysis,
            issues: issues.sorted { lhs, rhs in
                if lhs.severity != rhs.severity {
                    return lhs.severity == .error
                }
                return lhs.code < rhs.code
            },
            limitations: [
                "Deck and deck-card checks are not available: the current GRDB schema has no deck tables.",
                "Fallback variantID/functionalCardID detection is not available: fallback provenance is not persisted."
            ]
        )
    }

    func exitCode(for report: DataQualityReport) -> CLIExitCode {
        report.hasBlockingErrors ? .validationFailed : .success
    }

    private func appendRequiredSetIssues(_ set: SetDiagnosticRow, to issues: inout [DataQualityIssue]) {
        appendIfBlank(
            set.code,
            issue: error("set_missing_code", "Set has empty code.", entity: "card_set", id: set.code),
            to: &issues
        )
        appendIfBlank(
            set.language,
            issue: error("set_missing_language", "Set has empty language.", entity: "card_set", id: set.code),
            to: &issues
        )
        appendIfBlank(
            set.name,
            issue: error("set_missing_name", "Set has empty name.", entity: "card_set", id: set.code),
            to: &issues
        )
    }

    private func appendRequiredCardIssues(
        _ card: CardDiagnosticRow,
        setKeys: Set<String>,
        to issues: inout [DataQualityIssue]
    ) {
        appendIfBlank(
            card.variantID,
            issue: error("card_missing_variant_id", "Card has empty variantID.", entity: "pokemon_card", id: card.id),
            to: &issues
        )
        appendIfBlank(
            card.functionalCardID,
            issue: error(
                "card_missing_functional_card_id",
                "Card has empty functionalCardID.",
                entity: "pokemon_card",
                id: card.variantID
            ),
            to: &issues
        )
        appendIfBlank(
            card.deckLimitID,
            issue: error("card_missing_deck_limit_id", "Card has empty deckLimitID.", entity: "pokemon_card", id: card.variantID),
            to: &issues
        )
        appendIfBlank(
            card.name,
            issue: error("card_missing_name", "Card has empty name.", entity: "pokemon_card", id: card.variantID),
            to: &issues
        )
        appendIfBlank(
            card.setCode,
            issue: error("card_missing_set_code", "Card has empty setCode.", entity: "pokemon_card", id: card.variantID),
            to: &issues
        )
        appendIfBlank(
            card.collectorNumber,
            issue: error(
                "card_missing_collector_number",
                "Card has empty collectorNumber.",
                entity: "pokemon_card",
                id: card.variantID
            ),
            to: &issues
        )
        if !card.setCode.isEmpty && !setKeys.contains("\(card.setCode)|\(card.language)") {
            issues.append(DataQualityIssue(
                severity: .error,
                code: "card_missing_set",
                message: "Card points to a set that does not exist for its language.",
                entity: "pokemon_card",
                entityID: card.variantID
            ))
        }
    }

    private func appendCardWarnings(
        _ card: CardDiagnosticRow,
        localizedMissingRuleIDs: Set<String>,
        to issues: inout [DataQualityIssue]
    ) {
        if card.cardType.lowercased() == CardType.unknown.rawValue {
            issues.append(warning("card_type_unknown", "Card has unknown cardType.", card))
        }
        if card.imageFront?.isEmpty != false {
            issues.append(warning("card_missing_image", "Card has no front image.", card))
        }
        if card.rarity?.isEmpty != false {
            issues.append(warning("card_missing_rarity", "Card has no rarity.", card))
        }
        if card.hasEmptyRules && !localizedMissingRuleIDs.contains(card.variantID) {
            issues.append(warning("card_missing_rule_blocks", "Card has empty rule blocks.", card))
        }
        if card.cardType.lowercased() == CardType.pokemon.rawValue, card.pokemonDetailsJSON?.isEmpty != false {
            issues.append(warning("pokemon_missing_details", "Pokemon card has no PokemonDetails.", card))
        }
        if card.cardType.lowercased() == CardType.trainer.rawValue, card.trainerDetailsJSON?.isEmpty != false {
            issues.append(warning("trainer_missing_details", "Trainer card has no TrainerDetails.", card))
        }
        if card.cardType.lowercased() == CardType.energy.rawValue, card.energyDetailsJSON?.isEmpty != false {
            issues.append(warning("energy_missing_details", "Energy card has no EnergyDetails.", card))
        }
        if card.sourceProvider.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(warning("source_metadata_missing", "Card has no source provider metadata.", card))
        }
    }

    private func warning(_ code: String, _ message: String, _ card: CardDiagnosticRow) -> DataQualityIssue {
        DataQualityIssue(severity: .warning, code: code, message: message, entity: "pokemon_card", entityID: card.variantID)
    }

    private func error(_ code: String, _ message: String, entity: String, id: String?) -> DataQualityIssue {
        DataQualityIssue(severity: .error, code: code, message: message, entity: entity, entityID: id)
    }

    private func appendIfBlank(_ value: String, issue: DataQualityIssue, to issues: inout [DataQualityIssue]) {
        guard value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        issues.append(issue)
    }

    private func buildSummary(snapshot: DataQualitySnapshot, duplicateVariantIDCount: Int) -> DataQualitySummary {
        let cards = snapshot.cards
        return DataQualitySummary(
            seriesCount: snapshot.series.count,
            setsCount: snapshot.sets.count,
            cardsCount: cards.count,
            ownershipRowsCount: snapshot.ownerships.count,
            decksCount: nil,
            uniqueVariantIDCount: Set(cards.map(\.variantID).filter { !$0.isEmpty }).count,
            uniqueFunctionalCardIDCount: Set(cards.map(\.functionalCardID).filter { !$0.isEmpty }).count,
            uniqueDeckLimitIDCount: Set(cards.map(\.deckLimitID).filter { !$0.isEmpty }).count,
            duplicateVariantIDCount: duplicateVariantIDCount,
            pokemonCount: cards.filter { $0.cardType.lowercased() == CardType.pokemon.rawValue }.count,
            trainerCount: cards.filter { $0.cardType.lowercased() == CardType.trainer.rawValue }.count,
            energyCount: cards.filter { $0.cardType.lowercased() == CardType.energy.rawValue }.count,
            unknownTypeCount: cards.filter { $0.cardType.lowercased() == CardType.unknown.rawValue }.count,
            cardsWithImageCount: cards.filter { $0.imageFront?.isEmpty == false }.count,
            cardsWithoutImageCount: cards.filter { $0.imageFront?.isEmpty != false }.count,
            totalOwnedCopies: snapshot.ownerships.reduce(0) { $0 + $1.copiesCount },
            negativeOwnershipRowsCount: snapshot.ownerships.filter { $0.copiesCount < 0 }.count
        )
    }

    private func duplicateVariantIDCount(_ groups: [String: [CardDiagnosticRow]]) -> Int {
        groups.values.filter { rows in
            guard let first = rows.first else { return false }
            return !first.variantID.isEmpty && rows.count > 1
        }.count
    }

    private func appendLanguageFallbackIssues(
        analysis: LanguageFallbackAnalysis,
        snapshot: DataQualitySnapshot,
        to issues: inout [DataQualityIssue]
    ) {
        let fallbackByIdentity = fallbackCardsByIdentity(snapshot: snapshot, fallbackLanguage: analysis.fallbackLanguage)
        for card in snapshot.cards where card.language == analysis.primaryLanguage && card.hasEmptyRules {
            let fallback = fallbackByIdentity[cardIdentityKey(card)]
            let issue: DataQualityIssue
            if let fallback, !fallback.hasEmptyRules {
                issue = warning("fallback_rules_available", "Localized rules are empty but fallback en-US rules are available.", card)
            } else if fallback == nil {
                issue = warning("missing_rules_no_fallback", "Localized rules are empty and no fallback en-US card exists.", card)
            } else {
                issue = warning("provider_gap_all_languages", "Rules are empty in both localized and fallback en-US cards.", card)
            }
            issues.append(issue)
        }
    }

    private func buildLanguageFallbackAnalysis(snapshot: DataQualitySnapshot) -> LanguageFallbackAnalysis {
        buildLanguageFallbackAnalysis(snapshot: snapshot, primaryLanguage: "it-IT", fallbackLanguage: "en-US")
    }

    func buildLanguageFallbackAnalysis(
        snapshot: DataQualitySnapshot,
        primaryLanguage: String,
        fallbackLanguage: String
    ) -> LanguageFallbackAnalysis {
        let fallbackByIdentity = fallbackCardsByIdentity(snapshot: snapshot, fallbackLanguage: fallbackLanguage)
        var setBuckets: [String: SetFallbackAccumulator] = [:]
        var fallbackAvailable = 0
        var fallbackUnavailable = 0
        var providerGap = 0

        for card in snapshot.cards where card.language == primaryLanguage && card.hasEmptyRules {
            var bucket = setBuckets[card.setCode] ?? SetFallbackAccumulator(setCode: card.setCode)
            bucket.missingLocalizedRules += 1
            if let fallback = fallbackByIdentity[cardIdentityKey(card)] {
                if fallback.hasEmptyRules {
                    providerGap += 1
                    bucket.providerGapAllLanguages += 1
                } else {
                    fallbackAvailable += 1
                    bucket.fallbackAvailable += 1
                }
            } else {
                fallbackUnavailable += 1
                bucket.fallbackUnavailable += 1
            }
            setBuckets[card.setCode] = bucket
        }

        return LanguageFallbackAnalysis(
            primaryLanguage: primaryLanguage,
            fallbackLanguage: fallbackLanguage,
            cardsWithMissingLocalizedRules: fallbackAvailable + fallbackUnavailable + providerGap,
            fallbackAvailable: fallbackAvailable,
            fallbackUnavailable: fallbackUnavailable,
            providerGapAllLanguages: providerGap,
            topSetsByFallbackAvailability: setBuckets.values
                .map(\.row)
                .sorted {
                    if $0.fallbackAvailable != $1.fallbackAvailable {
                        return $0.fallbackAvailable > $1.fallbackAvailable
                    }
                    return $0.setCode < $1.setCode
                }
                .prefix(10)
                .map { $0 }
        )
    }

    private func cardIdentityKey(_ card: CardDiagnosticRow) -> String {
        "\(card.setCode)|\(card.collectorNumber)"
    }

    private func fallbackCardsByIdentity(
        snapshot: DataQualitySnapshot,
        fallbackLanguage: String
    ) -> [String: CardDiagnosticRow] {
        let grouped = Dictionary(grouping: snapshot.cards.filter { $0.language == fallbackLanguage }, by: cardIdentityKey)
        return grouped.mapValues { cards in
            cards.first(where: { !$0.hasEmptyRules }) ?? cards[0]
        }
    }
}

private struct SetFallbackAccumulator {
    let setCode: String
    var missingLocalizedRules = 0
    var fallbackAvailable = 0
    var fallbackUnavailable = 0
    var providerGapAllLanguages = 0

    var row: SetFallbackAvailability {
        SetFallbackAvailability(
            setCode: setCode,
            missingLocalizedRules: missingLocalizedRules,
            fallbackAvailable: fallbackAvailable,
            fallbackUnavailable: fallbackUnavailable,
            providerGapAllLanguages: providerGapAllLanguages
        )
    }
}

extension CardDiagnosticRow {
    var hasEmptyRules: Bool {
        rulesJSON == "[]" || rulesJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
