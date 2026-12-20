import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Variant picker, pending-proposal banner and per-variant actions
/// (rename, archive, delete) for the competition screen.
struct DeckVariantSectionView: View {
    @Environment(\.appTheme) private var appTheme
    let model: DeckCompetitionViewModel
    @Binding var variantPendingDeletion: DeckVariant?
    @Binding var variantPendingRename: DeckVariant?
    @Binding var renameText: String
    @Binding var renameNotes: String

    @ViewBuilder
    var body: some View {
        if let proposal = model.pendingProposal {
            Section {
                Label(L10n.Decks.Competition.variantProposal(proposal.suggestedName), systemImage: "arrow.triangle.branch")
                Text(L10n.Decks.Competition.variantProposalExplanation)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                Button(L10n.Decks.Competition.createVariant) {
                    Task { await model.confirmProposal() }
                }
                .accessibilityIdentifier("competition.createVariant")
            } header: {
                Text(L10n.Decks.Competition.variants)
            }
        }
        if !model.selectableVariants.isEmpty {
            Section(L10n.Decks.Competition.variants) {
                ForEach(model.selectableVariants) { variant in
                    variantRow(variant)
                }
            }
        }
    }

    private func variantRow(_ variant: DeckVariant) -> some View {
        Button {
            model.selectVariant(variant)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    Text(variant.name)
                        .font(.subheadline.weight(.semibold))
                    Text(variantSubtitle(variant))
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    if let parent = model.parentVariant(of: variant) {
                        Text(L10n.Decks.Competition.variantDiff(
                            parent.name,
                            variant.diff(from: parent).map { entry in
                                let sign = entry.quantityDelta > 0 ? "+" : ""
                                return "\(sign)\(entry.quantityDelta) \(entry.deckLimitID)"
                            }.joined(separator: ", ")
                        ))
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    if let notes = variant.notes {
                        Text(notes)
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
                Spacer()
                if model.selectedVariant?.id == variant.id {
                    Image(systemName: "checkmark")
                        .foregroundStyle(appTheme.palette.accent)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("competition.variant")
        .swipeActions(allowsFullSwipe: false) {
            Button {
                renameText = variant.name
                renameNotes = variant.notes ?? ""
                variantPendingRename = variant
            } label: {
                Label(L10n.Decks.Competition.renameVariant, systemImage: "pencil")
            }
            if !variant.isCurrent {
                Button {
                    Task { await model.setArchived(variant, archived: !variant.isArchived) }
                } label: {
                    Label(
                        variant.isArchived
                            ? L10n.Decks.Competition.unarchiveVariant
                            : L10n.Decks.Competition.archiveVariant,
                        systemImage: "archivebox"
                    )
                }
            }
            Button(role: .destructive) {
                variantPendingDeletion = variant
            } label: {
                Label(L10n.Decks.Competition.delete, systemImage: "trash")
            }
        }
    }

    private func variantSubtitle(_ variant: DeckVariant) -> String {
        var parts = [L10n.Decks.Competition.variantMatches(model.matchCount(for: variant))]
        if variant.isCurrent {
            parts.append(L10n.Decks.Competition.currentVariant)
        }
        if variant.isArchived {
            parts.append(L10n.Decks.Competition.archivedVariant)
        }
        return parts.joined(separator: " · ")
    }
}
