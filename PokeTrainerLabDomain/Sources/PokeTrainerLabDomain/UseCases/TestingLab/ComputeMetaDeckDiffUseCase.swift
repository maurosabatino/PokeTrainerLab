import Foundation

/// Descriptive diff of a deck variant against the published lists of one
/// archetype in a declared meta sample: inclusion rates, cards the field
/// plays that the variant does not, and vice versa. No verdict is
/// computed — deviations are shown with their sample size.
///
/// Matching: variant entries are keyed by `deckLimitID`
/// (`decklimit_<type>_<canonical-english-name>`), published lists carry
/// English card names. Both sides are reduced to
/// `<section>|<folded name with hyphens>`; a variant entry whose
/// `deckLimitID` does not follow that shape (legacy/test ids) falls back
/// to its raw id and simply will not match a field card, surfacing as
/// `variantOnly` instead of being silently dropped.
public struct ComputeMetaDeckDiffUseCase: Sendable {
    public init() {}

    public func execute(
        variantEntries: [DeckVariantEntry],
        archetypeName: String,
        publishedLists: [MetaPublishedList],
        descriptor: MetaSampleDescriptor
    ) -> MetaDeckDiff {
        let wanted = archetypeName.normalizedForSearch
        let usable = publishedLists.filter {
            $0.archetypeName.normalizedForSearch == wanted && !$0.entries.isEmpty
        }
        let sampleLists = usable.count

        var field: [String: FieldAggregate] = [:]
        for list in usable {
            var perList: [String: MetaListEntry] = [:]
            for entry in list.entries where entry.quantity > 0 {
                let key = Self.key(section: entry.section, cardName: entry.cardName)
                let existing = perList[key]
                perList[key] = MetaListEntry(
                    cardName: existing?.cardName ?? entry.cardName,
                    section: entry.section,
                    quantity: (existing?.quantity ?? 0).saturatedAdding(entry.quantity)
                )
            }
            for (key, entry) in perList {
                var aggregate = field[key] ?? FieldAggregate(
                    cardName: entry.cardName, section: entry.section
                )
                aggregate.listsIncluding += 1
                aggregate.totalCopies = aggregate.totalCopies.saturatedAdding(entry.quantity)
                aggregate.minCopies = min(aggregate.minCopies ?? entry.quantity, entry.quantity)
                aggregate.maxCopies = max(aggregate.maxCopies ?? entry.quantity, entry.quantity)
                field[key] = aggregate
            }
        }

        var variant: [String: VariantAggregate] = [:]
        for entry in variantEntries where entry.quantity > 0 {
            let parsed = Self.parseDeckLimitID(entry.deckLimitID)
            let key = parsed.map { Self.key(section: $0.section, cardName: $0.slug) }
                ?? "unknown|\(entry.deckLimitID.normalizedForSearch)"
            var aggregate = variant[key] ?? VariantAggregate(
                displayName: parsed?.displayName ?? entry.deckLimitID,
                section: parsed?.section ?? .unknown
            )
            aggregate.quantity = aggregate.quantity.saturatedAdding(entry.quantity)
            variant[key] = aggregate
        }

        var rows: [MetaDiffRow] = []
        for key in Set(field.keys).union(variant.keys) {
            let fieldEntry = field[key]
            let variantEntry = variant[key]
            rows.append(MetaDiffRow(
                cardName: fieldEntry?.cardName ?? variantEntry?.displayName ?? key,
                section: fieldEntry?.section ?? variantEntry?.section ?? .unknown,
                variantQuantity: variantEntry?.quantity ?? 0,
                listsIncluding: fieldEntry?.listsIncluding ?? 0,
                sampleLists: sampleLists,
                fieldMinCopies: fieldEntry?.minCopies,
                fieldMaxCopies: fieldEntry?.maxCopies,
                fieldAverageCopies: fieldEntry.map {
                    $0.listsIncluding > 0
                        ? Double($0.totalCopies) / Double($0.listsIncluding) : 0
                }
            ))
        }
        rows.sort { lhs, rhs in
            if lhs.inclusionRate != rhs.inclusionRate {
                return lhs.inclusionRate > rhs.inclusionRate
            }
            if lhs.variantQuantity != rhs.variantQuantity {
                return lhs.variantQuantity > rhs.variantQuantity
            }
            return lhs.cardName.normalizedForSearch < rhs.cardName.normalizedForSearch
        }
        return MetaDeckDiff(
            archetypeName: archetypeName,
            descriptor: descriptor,
            sampleLists: sampleLists,
            excludedLists: publishedLists.count - sampleLists,
            rows: rows
        )
    }

    private struct FieldAggregate {
        let cardName: String
        let section: DeckSection
        var listsIncluding = 0
        var totalCopies = 0
        var minCopies: Int?
        var maxCopies: Int?
    }

    private struct VariantAggregate {
        let displayName: String
        let section: DeckSection
        var quantity = 0
    }

    private struct ParsedDeckLimitID {
        let section: DeckSection
        let slug: String
        let displayName: String
    }

    /// `decklimit_trainer_boss's-orders` -> section `.trainer`, slug
    /// `boss's-orders`, display `Boss's Orders` (derived, only used when
    /// the field has no spelling of its own to show).
    private static func parseDeckLimitID(_ deckLimitID: String) -> ParsedDeckLimitID? {
        let parts = deckLimitID.split(separator: "_", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0] == "decklimit",
              let section = DeckSection(rawValue: parts[1]), section != .unknown,
              !parts[2].isEmpty else {
            return nil
        }
        let display = parts[2]
            .split(separator: "-")
            .map { word in word.prefix(1).uppercased() + word.dropFirst() }
            .joined(separator: " ")
        return ParsedDeckLimitID(section: section, slug: parts[2], displayName: display)
    }

    private static func key(section: DeckSection, cardName: String) -> String {
        let folded = cardName
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(section.rawValue)|\(folded)"
    }
}
