import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct DeckValidationSection: View {
    @Environment(\.appTheme) private var appTheme
    let issues: [DeckValidationIssue]
    let format: DeckFormat
    let isLoading: Bool

    var body: some View {
        if !isLoading {
            Section(L10n.Decks.Detail.validationSection) {
                if issues.isEmpty {
                    Label(L10n.Decks.Detail.validDeck, systemImage: "checkmark.seal.fill")
                        .foregroundStyle(appTheme.palette.success)
                } else {
                    ForEach(issues, id: \.self) { issue in
                        validationIssueRow(issue)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func validationIssueRow(_ issue: DeckValidationIssue) -> some View {
        switch issue {
        case let .invalidTotalCards(current, expected):
            Label(
                L10n.Decks.Validation.invalidTotal(current: current, expected: expected),
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(appTheme.palette.danger)

        case let .tooManyCopies(deckLimitID, quantity, maximum):
            Label(
                L10n.Decks.Validation.tooManyCopies(name: deckLimitID, quantity: quantity, maximum: maximum),
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(appTheme.palette.danger)

        case let .tooManyAceSpec(quantity, maximum):
            Label(
                L10n.Decks.Validation.tooManyAceSpec(quantity: quantity, maximum: maximum),
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(appTheme.palette.danger)

        case let .tooManyRadiant(quantity, maximum):
            Label(
                L10n.Decks.Validation.tooManyRadiant(quantity: quantity, maximum: maximum),
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(appTheme.palette.danger)

        case let .unresolvedVariant(variantID):
            Label(
                L10n.Decks.Validation.unresolvedVariant(variantID),
                systemImage: "questionmark.circle.fill"
            )
            .foregroundStyle(appTheme.palette.warning)

        case let .illegalInFormat(cardName, regulationMark):
            let markText = regulationMark.map { " (\($0))" } ?? ""
            Label(
                L10n.Decks.Validation.illegalInFormat(cardName: cardName, formatName: format.displayName, markText: markText),
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(appTheme.palette.danger)
        }
    }
}
