import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Shared rendering of one CardTrader lookup outcome: Zero minimum,
/// honest cache/no-delivery disclaimers, mapping confirmation, and
/// typed errors. Used by card detail and the watchlist so the honesty
/// copy exists exactly once.
struct CardTraderQuoteView: View {
    let outcome: CardTraderQuoteOutcome?
    let isLoading: Bool
    let errorMessage: String?
    let onRefresh: () async -> Void
    let onConfirm: (CardTraderMappingCandidate, CardTraderCardReference) async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HStack {
                Label(L10n.CardTrader.quoteTitle, systemImage: "storefront")
                    .font(.headline)
                    .foregroundStyle(PTLColors.primaryText)
                Spacer()
                if isLoading {
                    ProgressView()
                } else if showsRefresh {
                    Button {
                        Task { await onRefresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel(L10n.CardTrader.quoteRefresh)
                }
            }
            content
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(PTLColors.warning)
            }
        }
    }

    private var showsRefresh: Bool {
        switch outcome {
        case .quote?, .mappingNotFound?:
            return true
        case .disabled?, .noToken?, .needsConfirmation?, nil:
            return false
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading, outcome == nil {
            Text(L10n.CardTrader.quoteLoading)
                .font(.footnote)
                .foregroundStyle(PTLColors.secondaryText)
        }
        switch outcome {
        case .disabled?:
            hint(L10n.CardTrader.quoteDisabledHint)
        case .noToken?:
            hint(L10n.CardTrader.quoteNoTokenHint)
        case .mappingNotFound?:
            hint(L10n.CardTrader.mappingNotFound)
        case .needsConfirmation(let reference, let candidates)?:
            confirmation(reference: reference, candidates: candidates)
        case .quote(let quote)?:
            quoteContent(quote)
        case nil:
            EmptyView()
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(PTLColors.secondaryText)
    }

    @ViewBuilder
    private func quoteContent(_ quote: CardTraderQuote) -> some View {
        if let minimum = quote.minimumZeroPriceEUR {
            Text(
                L10n.CardTrader.quoteMinimumZero(
                    minimum.formatted(.currency(code: "EUR"))
                )
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PTLColors.primaryText)
            if let seller = quote.zeroOffers.first?.sellerUsername {
                Text(L10n.CardTrader.quoteSeller(seller))
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }
        } else {
            hint(L10n.CardTrader.quoteNoZeroOffers)
        }
        Text(
            L10n.CardTrader.quoteOffersCount(
                matching: quote.zeroOffers.count, total: quote.totalOfferCount
            )
        )
        .font(.caption)
        .foregroundStyle(PTLColors.secondaryText)
        Text(
            L10n.CardTrader.quoteFetchedAt(
                quote.fetchedAt.formatted(date: .abbreviated, time: .shortened)
            )
        )
        .font(.caption)
        .foregroundStyle(PTLColors.secondaryText)
        hint(L10n.CardTrader.quoteCacheNote)
        hint(L10n.CardTrader.quoteNoDeliveryNote)
    }

    @ViewBuilder
    private func confirmation(
        reference: CardTraderCardReference,
        candidates: [CardTraderMappingCandidate]
    ) -> some View {
        Text(L10n.CardTrader.mappingAmbiguousTitle)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PTLColors.primaryText)
        hint(L10n.CardTrader.mappingAmbiguousHint)
        ForEach(candidates) { candidate in
            Button {
                Task { await onConfirm(candidate, reference) }
            } label: {
                HStack(spacing: PTLSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(candidate.blueprint.name)
                            .font(.subheadline)
                            .foregroundStyle(PTLColors.primaryText)
                        Text(verbatim: candidateDetail(candidate))
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
                    }
                    Spacer()
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(PTLColors.accentText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("cardtrader.mapping.candidate")
        }
    }

    private func candidateDetail(_ candidate: CardTraderMappingCandidate) -> String {
        var parts: [String] = []
        if let number = candidate.blueprint.collectorNumber {
            parts.append("#\(number)")
        }
        if let version = candidate.blueprint.version, !version.isEmpty {
            parts.append(version)
        }
        if let expansion = candidate.expansionName {
            parts.append(expansion)
        }
        parts.append("blueprint \(candidate.blueprint.id)")
        return parts.joined(separator: " · ")
    }
}

/// Deck-completion Zero cost summary, shared by shopping list and the
/// deck detail gap section. Totals always travel with their caveats:
/// unpriced/partial/ambiguous counts and the cache/no-delivery note.
struct CardTraderDeckCostView: View {
    @State private var calculationID: UUID?
    let outcome: CardTraderDeckCostOutcome?
    let isLoading: Bool
    let errorMessage: String?
    let onCalculate: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HStack {
                Label(L10n.CardTrader.deckCostTitle, systemImage: "storefront")
                    .font(.headline)
                    .foregroundStyle(PTLColors.primaryText)
                Spacer()
                if isLoading {
                    ProgressView()
                }
            }
            if let outcome {
                summary(outcome)
            } else if isLoading {
                Text(L10n.CardTrader.deckCostLoading)
                    .font(.footnote)
                    .foregroundStyle(PTLColors.secondaryText)
            }
            Button {
                calculationID = UUID()
            } label: {
                Label(
                    L10n.CardTrader.deckCostButton,
                    systemImage: "calculator"
                )
            }
            .disabled(isLoading)
            .accessibilityIdentifier("cardtrader.deckCost.calculate")
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(PTLColors.warning)
            }
        }
        .task(id: calculationID) {
            guard calculationID != nil else { return }
            await onCalculate()
        }
    }

    @ViewBuilder
    private func summary(_ outcome: CardTraderDeckCostOutcome) -> some View {
        Text(
            L10n.CardTrader.deckCostTotal(
                outcome.cost.coveredTotalEUR.formatted(.currency(code: "EUR"))
            )
        )
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(PTLColors.primaryText)
        if outcome.cost.unpricedLineCount > 0 {
            note(L10n.CardTrader.deckCostUnpriced(outcome.cost.unpricedLineCount))
        }
        if outcome.cost.partiallyCoveredLineCount > 0 {
            note(
                L10n.CardTrader.deckCostPartial(
                    outcome.cost.partiallyCoveredLineCount
                )
            )
        }
        if outcome.ambiguousLineCount > 0 {
            note(L10n.CardTrader.deckCostAmbiguous(outcome.ambiguousLineCount))
        }
        if outcome.failedLineCount > 0 {
            note(L10n.CardTrader.deckCostFailed(outcome.failedLineCount))
        }
        ForEach(outcome.cost.lines) { line in
            lineRow(line)
        }
        note(L10n.CardTrader.deckCostNote)
    }

    @ViewBuilder
    private func lineRow(_ line: CardTraderDeckCostLine) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(line.name)
                    .font(.subheadline)
                    .foregroundStyle(PTLColors.primaryText)
                Spacer()
                Text(verbatim: "−\(line.missingCopies)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.warning)
            }
            if let unit = line.minimumUnitPriceEUR,
               let covered = line.coveredCostEUR {
                Text(
                    L10n.CardTrader.deckCostLine(
                        unit: unit.formatted(.currency(code: "EUR")),
                        covered: covered.formatted(.currency(code: "EUR"))
                    )
                )
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
                if !line.isFullyCovered {
                    Text(
                        L10n.CardTrader.deckCostCovered(
                            covered: line.coveredCopies,
                            missing: line.missingCopies
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(PTLColors.warning)
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(PTLColors.secondaryText)
    }
}
