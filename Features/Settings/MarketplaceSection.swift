import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// "Prezzi" settings: which marketplaces show per catalog
/// (CardTrader primary, then Cardmarket; both on by default for
/// both catalogs), where their links open, and the minimum
/// condition / preferred languages for offers. Changes persist
/// immediately and card detail updates through the shared store.
/// Separate from the CardTrader BYOK opt-in below, which gates API
/// access with the user's own token.
struct MarketplaceSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var catalog: MarketplaceCatalog = .international
    let store: MarketplacePreferencesStore

    var body: some View {
        Section {
            Picker(
                L10n.Settings.Marketplace.catalogLabel,
                selection: $catalog
            ) {
                ForEach(MarketplaceCatalog.allCases, id: \.self) { catalog in
                    Text(L10n.Settings.Marketplace.catalogTitle(catalog))
                        .tag(catalog)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings.marketplace.catalog")

            ForEach(MarketplaceSearch.allCases, id: \.self) { marketplace in
                Toggle(
                    isOn: Binding(
                        get: {
                            store.preferences.selection(for: catalog)
                                .isEnabled(marketplace)
                        },
                        set: {
                            store.setEnabled($0, for: marketplace, in: catalog)
                        }
                    )
                ) {
                    VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                        Text(L10n.Settings.Marketplace.toggleTitle(marketplace))
                        if marketplace == MarketplacePreferences.primaryMarketplace {
                            Text(L10n.Settings.Marketplace.primary)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(appTheme.palette.accentText)
                        }
                    }
                }
                .accessibilityIdentifier(
                    "settings.marketplace.\(catalog.rawValue).\(marketplace.rawValue)"
                )
            }

            Picker(
                L10n.Settings.Marketplace.linkOpeningLabel,
                selection: Binding(
                    get: { store.preferences.linkOpening },
                    set: { store.setLinkOpening($0) }
                )
            ) {
                ForEach(MarketplaceLinkOpening.allCases, id: \.self) { opening in
                    Text(L10n.Settings.Marketplace.linkOpeningTitle(opening))
                        .tag(opening)
                }
            }
            .accessibilityIdentifier("settings.marketplace.linkOpening")

            Picker(
                L10n.Settings.Marketplace.minimumConditionLabel,
                selection: Binding(
                    get: { store.preferences.minimumCondition },
                    set: { store.setMinimumCondition($0) }
                )
            ) {
                ForEach(
                    MarketplaceMinimumCondition.allCases, id: \.self
                ) { condition in
                    Text(L10n.Settings.Marketplace.conditionTitle(condition))
                        .tag(condition)
                }
            }
            .accessibilityIdentifier("settings.marketplace.minimumCondition")

            languageRows
        } header: {
            Text(L10n.Settings.Marketplace.sectionTitle)
        } footer: {
            Text(L10n.Settings.Marketplace.footer)
        }
    }

    /// Preferred offer languages as checkmark rows; none selected
    /// means no language preference.
    @ViewBuilder
    private var languageRows: some View {
        Text(L10n.Settings.Marketplace.languagesLabel)
            .font(.subheadline.weight(.semibold))
        ForEach(
            MarketplacePreferences.supportedLanguageCodes, id: \.self
        ) { code in
            let isSelected = store.preferences.languageCodes.contains(code)
            Button {
                store.setLanguage(code, enabled: !isSelected)
            } label: {
                HStack {
                    Text(verbatim: code.uppercased())
                        .foregroundStyle(appTheme.palette.textPrimary)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(appTheme.palette.accentText)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.marketplace.language.\(code)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}
