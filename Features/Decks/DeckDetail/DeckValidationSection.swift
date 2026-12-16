import PokeTrainerLabDomain
import SwiftUI

struct DeckValidationSection: View {
    let issues: [DeckValidationIssue]
    let format: DeckFormat
    let isLoading: Bool

    var body: some View {
        if !isLoading {
            Section(L10n.Decks.Detail.validationSection) {
                if issues.isEmpty {
                    Label(L10n.Decks.Detail.validDeck, systemImage: "checkmark.seal.fill")
                        .foregroundStyle(PTLColors.success)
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
                "\(current) carte invece di \(expected)",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(PTLColors.validationError)

        case let .tooManyCopies(deckLimitID, quantity, maximum):
            Label(
                "\(deckLimitID): \(quantity) copie (max \(maximum))",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(PTLColors.validationError)

        case let .tooManyAceSpec(quantity, maximum):
            Label(
                "ACE SPEC: \(quantity) copie (max \(maximum))",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(PTLColors.validationError)

        case let .tooManyRadiant(quantity, maximum):
            Label(
                "Radiant: \(quantity) copie (max \(maximum))",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(PTLColors.validationError)

        case let .unresolvedVariant(variantID):
            Label(
                "Variante non trovata: \(variantID)",
                systemImage: "questionmark.circle.fill"
            )
            .foregroundStyle(PTLColors.warning)

        case let .illegalInFormat(cardName, regulationMark):
            let markText = regulationMark.map { " (\($0))" } ?? ""
            Label(
                "\(cardName): illegale in \(format.displayName)\(markText)",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(PTLColors.validationError)
        }
    }
}
