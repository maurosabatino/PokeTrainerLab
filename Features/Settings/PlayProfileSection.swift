import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Settings section for the Play! Pokémon identity printed on the
/// official deck list form. Edits save locally as they are made (the
/// profile repository is UserDefaults-backed); the same fields are
/// editable from the deck list export sheet.
struct PlayProfileSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var draft: PlayIdentityDraft
    private let viewModel: UserProfileViewModel

    init(viewModel: UserProfileViewModel) {
        self.viewModel = viewModel
        _draft = State(initialValue: PlayIdentityDraft(profile: viewModel.profile))
    }

    var body: some View {
        Section {
            PlayIdentityFields(
                firstName: $draft.firstName,
                lastName: $draft.lastName,
                playerID: $draft.playerID,
                hasDateOfBirth: $draft.hasDateOfBirth,
                dateOfBirth: $draft.dateOfBirth,
                ageDivisionOverride: $draft.ageDivisionOverride
            )
        } header: {
            Text(L10n.Settings.Profile.playSectionTitle)
        } footer: {
            Text(L10n.Settings.Profile.playNote)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        .onChange(of: draft) { _, newDraft in
            viewModel.updatePlayIdentity(newDraft)
        }
    }
}
