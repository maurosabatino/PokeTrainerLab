import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Visible ownership segment on the expansion screen: every slot,
/// only slots with at least one owned variant, or only the gaps.
enum ExpansionOwnershipFilter: String, CaseIterable, Hashable, Sendable {
    case all
    case owned
    case missing

    var label: String {
        switch self {
        case .all: L10n.Common.all
        case .owned: L10n.Collection.Expansion.OwnershipFilter.owned
        case .missing: L10n.Collection.Expansion.OwnershipFilter.missing
        }
    }
}

/// Dex-style set statistics, computed once from the cards and
/// ownership already loaded by `ExpansionViewModel` — never in a
/// view body and never with extra queries. Breakdowns are
/// slot-based (one row unit per collector-number slot, like the
/// regular completion), so foil variants do not inflate them.
struct ExpansionStats: Equatable {
    struct BreakdownRow: Identifiable, Equatable {
        let id: String
        let label: String
        let owned: Int
        let total: Int

        var ratio: Double {
            total > 0 ? Double(owned) / Double(total) : 0
        }
    }

    let ownedSlots: Int
    let totalSlots: Int
    let ownedVariants: Int
    let totalVariants: Int
    let totalCopies: Int
    let rarityBreakdown: [BreakdownRow]
    let typeBreakdown: [BreakdownRow]
    /// Empty for sets persisted before illustrator wiring, until
    /// they re-sync; the view hides the section rather than
    /// inventing data.
    let illustratorBreakdown: [BreakdownRow]

    var missingSlots: Int { max(0, totalSlots - ownedSlots) }

    var completionRatio: Double {
        totalSlots > 0 ? Double(ownedSlots) / Double(totalSlots) : 0
    }

}

/// Keep navigation identity cheap even when the snapshot has many rows.
struct ExpansionStatsRoute: Hashable {
    private let id = UUID()
    let setName: String
    let stats: ExpansionStats

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum ExpansionStatsBuilder {
    /// Single pass over the loaded cards. Headline counts reuse the
    /// ownership summary when present so the ring, the master-set
    /// figure and the existing summary line can never disagree.
    static func build(
        cards: [PokemonCard],
        ownershipsByVariantID: [String: CardOwnership],
        summary: ExpansionOwnershipSummary?,
            ) -> ExpansionStats? {
        guard !cards.isEmpty else { return nil }

        var representativeBySlot: [String: PokemonCard] = [:]
        var ownedSlotIDs: Set<String> = []
        var ownedVariantIDs: Set<String> = []
        var totalCopies = 0

        for card in cards {
            let slotID = CollectionSlotIdentity(
                setCode: card.setCode,
                collectorNumber: card.collectorNumber.full,
                functionalCardID: card.identity.functionalCardID
            ).rawValue
            if representativeBySlot[slotID] == nil {
                representativeBySlot[slotID] = card
            }
            if let ownership = ownershipsByVariantID[card.identity.variantID],
               ownership.isOwned {
                ownedSlotIDs.insert(slotID)
                ownedVariantIDs.insert(card.identity.variantID)
                totalCopies += ownership.copiesCount
            }
        }

        var rarity: [String: (owned: Int, total: Int)] = [:]
        var types: [EnergyType: (owned: Int, total: Int)] = [:]
        var illustrators: [String: (owned: Int, total: Int)] = [:]

        for (slotID, card) in representativeBySlot {
            let isOwned = ownedSlotIDs.contains(slotID)
            if let designation = card.rarity?.designation, !designation.isEmpty {
                accumulate(&rarity, key: normalizedRarity(designation), isOwned: isOwned)
            }
            // Dual-type Pokémon count toward both types, as in Dex.
            for type in Set(card.pokemonDetails?.types ?? []) where type != .unknown {
                accumulate(&types, key: type, isOwned: isOwned)
            }
            if let illustrator = card.illustrator,
               !illustrator.isEmpty {
                accumulate(&illustrators, key: illustrator, isOwned: isOwned)
            }
        }

        // Master figures come from the loaded cards themselves, never
        // from persisted expansion metadata: metadata synced before a
        // variant-model fix kept counting phantom variants (30th read
        // 156/333), while the grid already showed the real rows.
        // Slot figures may reuse the summary, which is derived from
        // the same loaded cards.
        return ExpansionStats(
            ownedSlots: summary?.ownedRegularSlotsCount ?? ownedSlotIDs.count,
            totalSlots: summary?.totalRegularSlotsCount ?? representativeBySlot.count,
            ownedVariants: ownedVariantIDs.count,
            totalVariants: Set(cards.map(\.identity.variantID)).count,
            totalCopies: totalCopies,
            rarityBreakdown: sortedRows(rarity.map { key, entry in
                ExpansionStats.BreakdownRow(
                    id: key,
                    label: CardRarity(designation: key).italianName,
                    owned: entry.owned,
                    total: entry.total
                )
            }),
            typeBreakdown: sortedRows(types.map { type, entry in
                ExpansionStats.BreakdownRow(
                    id: type.rawValue,
                    label: type.italianName,
                    owned: entry.owned,
                    total: entry.total
                )
            }),
            illustratorBreakdown: Array(sortedRows(illustrators.map { name, entry in
                ExpansionStats.BreakdownRow(
                    id: name, label: name, owned: entry.owned, total: entry.total
                )
            }).prefix(5))
        )
    }

    private static func accumulate<Key: Hashable>(
        _ counts: inout [Key: (owned: Int, total: Int)],
        key: Key,
        isOwned: Bool
    ) {
        var entry = counts[key] ?? (owned: 0, total: 0)
        entry.total += 1
        if isOwned { entry.owned += 1 }
        counts[key] = entry
    }

    private static func sortedRows(
        _ rows: [ExpansionStats.BreakdownRow]
    ) -> [ExpansionStats.BreakdownRow] {
        rows.sorted { lhs, rhs in
            lhs.total != rhs.total
                ? lhs.total > rhs.total
                : lhs.label < rhs.label
        }
    }

    /// TCGDex ships "Double rare", Malie "DOUBLE_RARE": one
    /// canonical key so the same rarity never splits into two rows,
    /// and the existing Italian mapper recognises it.
    private static func normalizedRarity(_ designation: String) -> String {
        designation
            .uppercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
    }
}

/// Dedicated set-statistics screen, pushed from the expansion
/// overflow menu. Statistics used to live as an expandable header
/// card inside the expansion screen: it pushed the grid below the
/// fold and its breakdown rows re-rendered with every grid state
/// change. The expansion screen now stays lean (segment + grid)
/// and this screen renders only the precomputed `ExpansionStats`;
/// no computation in `body` beyond formatting.
struct ExpansionStatsView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let setName: String
    let stats: ExpansionStats

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                headlineCard
                breakdownCard
            }
            .padding()
        }
        .background(appTheme.palette.background)
        .navigationTitle(L10n.Collection.Expansion.Stats.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var headlineCard: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(verbatim: setName)
                .font(.headline)
                .foregroundStyle(PTLColors.primaryText)
            HStack(alignment: .center, spacing: PTLSpacing.md) {
                completionRing
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    figureRow(
                        label: CollectionDisplayMode.regular.title,
                        value: "\(stats.ownedSlots)/\(stats.totalSlots)"
                    )
                    figureRow(
                        label: CollectionDisplayMode.master.title,
                        value: "\(stats.ownedVariants)/\(stats.totalVariants)"
                    )
                    figureRow(
                        label: L10n.Collection.Expansion.OwnershipFilter.missing,
                        value: "\(stats.missingSlots)"
                    )
                    figureRow(
                        label: L10n.Collection.Expansion.Stats.copies,
                        value: "\(stats.totalCopies)"
                    )
                }
            }

        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            appTheme.palette.surface,
            in: RoundedRectangle(cornerRadius: PTLCornerRadius.card)
        )
        .ptlShadow(.subtle)
    }

    private var breakdownCard: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            breakdownSection(
                title: L10n.Collection.Expansion.Stats.rarity,
                rows: stats.rarityBreakdown,
                kind: .plain
            )
            breakdownSection(
                title: L10n.Collection.Expansion.Stats.types,
                rows: stats.typeBreakdown,
                kind: .energyType
            )
            breakdownSection(
                title: L10n.Collection.Expansion.Stats.illustrators,
                rows: stats.illustratorBreakdown,
                kind: .plain
            )
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            appTheme.palette.surface,
            in: RoundedRectangle(cornerRadius: PTLCornerRadius.card)
        )
        .ptlShadow(.subtle)
    }

    private var completionRing: some View {
        ZStack {
            Circle()
                .stroke(appTheme.palette.surfaceMuted, lineWidth: 9)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(stats.completionRatio, 0), 1)))
                .stroke(
                    appTheme.palette.accent,
                    style: StrokeStyle(lineWidth: 9, lineCap: .round)
                )
                .rotationEffect(Angle(degrees: -90))
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.6),
                    value: stats.completionRatio
                )
            VStack(spacing: 0) {
                Text(
                    stats.completionRatio,
                    format: .percent.precision(.fractionLength(1))
                )
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(appTheme.palette.textPrimary)
                Text(L10n.Collection.Expansion.Stats.completion)
                    .font(.caption2)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, PTLSpacing.xs)
        }
        .frame(width: 88, height: 88)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilitySummary))
    }

    private var accessibilitySummary: String {
        let percent = stats.completionRatio
            .formatted(.percent.precision(.fractionLength(1)))
        return "\(L10n.Collection.Expansion.Stats.completion) \(percent), "
            + "\(stats.ownedSlots)/\(stats.totalSlots)"
    }

    private func figureRow(label: String, value: String) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            Text(verbatim: label)
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.textSecondary)
            Spacer()
            Text(verbatim: value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(appTheme.palette.textPrimary)
        }
    }

    private enum BreakdownKind {
        case plain
        case energyType
    }

    @ViewBuilder
    private func breakdownSection(
        title: String,
        rows: [ExpansionStats.BreakdownRow],
        kind: BreakdownKind
    ) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(verbatim: title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textSecondary)
                ForEach(rows) { row in
                    breakdownRow(row, kind: kind)
                }
            }
        }
    }

    private func breakdownRow(
        _ row: ExpansionStats.BreakdownRow,
        kind: BreakdownKind
    ) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            if kind == .energyType {
                Circle()
                    .fill(EnergyType(rawValue: row.id).energyColor)
                    .frame(width: 8, height: 8)
            }
            Text(verbatim: row.label)
                .font(.footnote)
                .foregroundStyle(appTheme.palette.textPrimary)
                .lineLimit(1)
                .frame(width: 118, alignment: .leading)
            ProgressView(value: row.ratio)
                .progressViewStyle(.linear)
                .tint(appTheme.palette.accent)
            Text(verbatim: "\(row.owned)/\(row.total)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(appTheme.palette.textSecondary)
                .frame(width: 52, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
