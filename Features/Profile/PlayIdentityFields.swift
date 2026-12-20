import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Editable Play! Pokémon identity fields (first/last name, Player ID,
/// date of birth, age division), shared by Settings and the official
/// deck list export sheet so both edit exactly the same profile data.
/// The division defaults to "Automatic": computed from the date of
/// birth for the current season, with a manual override when picked.
struct PlayIdentityFields: View {
    @Environment(\.appTheme) private var appTheme
    @Binding var firstName: String
    @Binding var lastName: String
    @Binding var playerID: String
    @Binding var hasDateOfBirth: Bool
    @Binding var dateOfBirth: Date
    @Binding var ageDivisionOverride: PlayAgeDivision?

    var body: some View {
        LabeledContent(L10n.Settings.Profile.firstNameLabel) {
            TextField(L10n.Settings.Profile.firstNameLabel, text: $firstName)
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
        }
        LabeledContent(L10n.Settings.Profile.lastNameLabel) {
            TextField(L10n.Settings.Profile.lastNameLabel, text: $lastName)
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
        }
        LabeledContent(L10n.Settings.Profile.playerIDLabel) {
            TextField(L10n.Settings.Profile.playerIDLabel, text: $playerID)
                .multilineTextAlignment(.trailing)
                .keyboardType(.numberPad)
                .autocorrectionDisabled()
        }
        Toggle(L10n.Settings.Profile.dateOfBirthLabel, isOn: $hasDateOfBirth)
        if hasDateOfBirth {
            DatePicker(
                L10n.Settings.Profile.dateOfBirthLabel,
                selection: $dateOfBirth,
                in: ...Date.now,
                displayedComponents: .date
            )
        }
        Picker(
            L10n.Settings.Profile.ageDivisionLabel,
            selection: $ageDivisionOverride
        ) {
            Text(L10n.Settings.Profile.divisionAuto).tag(PlayAgeDivision?.none)
            ForEach(PlayAgeDivision.allCases, id: \.self) { division in
                Text(division.displayName).tag(PlayAgeDivision?.some(division))
            }
        }
        if ageDivisionOverride == nil, hasDateOfBirth {
            Text(L10n.Settings.Profile.divisionComputed(computedDivision.displayName))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    private var computedDivision: PlayAgeDivision {
        PlayAgeDivision.computed(
            birthYear: Calendar.current.component(.year, from: dateOfBirth),
            on: Date()
        )
    }
}

/// Draft state for `PlayIdentityFields`, seeded from a stored profile.
/// A legacy display name with no first/last name is split into the two
/// fields so the player only has to confirm it.
struct PlayIdentityDraft: Hashable {
    var firstName: String
    var lastName: String
    var playerID: String
    var hasDateOfBirth: Bool
    var dateOfBirth: Date
    var ageDivisionOverride: PlayAgeDivision?

    init(profile: UserProfile) {
        var first = profile.firstName
        var last = profile.lastName
        if first.isEmpty, last.isEmpty, !profile.displayName.isEmpty {
            let parts = profile.displayName
                .split(separator: " ", maxSplits: 1)
                .map(String.init)
            first = parts.first ?? ""
            last = parts.count > 1 ? parts[1] : ""
        }
        firstName = first
        lastName = last
        playerID = profile.playerID
        hasDateOfBirth = profile.dateOfBirth != nil
        dateOfBirth = profile.dateOfBirth?.date() ?? Date.now
        ageDivisionOverride = profile.ageDivisionOverride
    }

    /// The profile with the draft identity applied. The display name
    /// follows the full name when one is set, so the profile header and
    /// avatar stay in sync; every other field is preserved.
    func applied(to profile: UserProfile) -> UserProfile {
        var updated = profile
        updated.firstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.lastName = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.playerID = playerID.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.dateOfBirth = hasDateOfBirth ? PlayerBirthDate(date: dateOfBirth) : nil
        updated.ageDivisionOverride = ageDivisionOverride
        if !updated.playerName.isEmpty {
            updated.displayName = updated.playerName
        }
        return updated
    }
}
