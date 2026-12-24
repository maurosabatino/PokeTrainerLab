import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Native Form sheet for the owned-card filters. Options come from
/// the owned entries themselves (sets, rarities, types, languages
/// actually present), so a filter can never point at an empty slice
/// of the catalog. Every change applies immediately through the view
/// model; Reset clears back to "all".
struct MyCollectionFiltersSheet: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss

    let viewModel: MyCollectionViewModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(
                        L10n.MyCollection.Filter.set,
                        selection: filterBinding(\.setCode)
                    ) {
                        Text(L10n.Common.all).tag(String?.none)
                        ForEach(viewModel.availableSets, id: \.code) { set in
                            Text(verbatim: set.label).tag(String?.some(set.code))
                        }
                    }
                    Picker(
                        L10n.MyCollection.Filter.rarity,
                        selection: filterBinding(\.rarity)
                    ) {
                        Text(L10n.Common.all).tag(String?.none)
                        ForEach(viewModel.availableRarities, id: \.self) { rarity in
                            Text(verbatim: rarity).tag(String?.some(rarity))
                        }
                    }
                    Picker(
                        L10n.MyCollection.Filter.cardType,
                        selection: filterBinding(\.cardType)
                    ) {
                        Text(L10n.Common.all).tag(CardType?.none)
                        ForEach(viewModel.availableCardTypes, id: \.self) { type in
                            Text(type.myCollectionLabel).tag(CardType?.some(type))
                        }
                    }
                    Picker(
                        L10n.MyCollection.Filter.language,
                        selection: filterBinding(\.language)
                    ) {
                        Text(L10n.Common.all).tag(CardLanguage?.none)
                        ForEach(viewModel.availableLanguages, id: \.identifier) { language in
                            Text(verbatim: "\(language.flagEmoji) \(language.localizedName)")
                                .tag(CardLanguage?.some(language))
                        }
                    }
                }
                Section {
                    Picker(
                        L10n.MyCollection.Filter.finish,
                        selection: filterBinding(\.finish)
                    ) {
                        ForEach(MyCollectionFinishFilter.allCases, id: \.self) { finish in
                            Text(finish.label).tag(finish)
                        }
                    }
                    Picker(
                        L10n.MyCollection.Filter.copies,
                        selection: filterBinding(\.copies)
                    ) {
                        ForEach(MyCollectionCopiesFilter.allCases, id: \.self) { copies in
                            Text(copies.label).tag(copies)
                        }
                    }
                    Picker(
                        L10n.MyCollection.Filter.price,
                        selection: filterBinding(\.price)
                    ) {
                        ForEach(MyCollectionPriceFilter.allCases, id: \.self) { price in
                            Text(price.label).tag(price)
                        }
                    }
                }
                if viewModel.filters.activeCount > 0 {
                    Section {
                        Button(L10n.Common.reset, role: .destructive) {
                            viewModel.resetFilters()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(appTheme.palette.background)
            .navigationTitle(L10n.Common.filters)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) { dismiss() }
                }
            }
        }
    }

    /// Typed binding into one filter field; writing through the view
    /// model's `filters` property re-runs the pipeline and resets
    /// pagination.
    private func filterBinding<Value>(
        _ keyPath: WritableKeyPath<MyCollectionFilters, Value>
    ) -> Binding<Value> {
        Binding(
            get: { viewModel.filters[keyPath: keyPath] },
            set: { viewModel.filters[keyPath: keyPath] = $0 }
        )
    }
}

extension MyCollectionFinishFilter {
    var label: String {
        switch self {
        case .all: L10n.Common.all
        case .regular: L10n.MyCollection.Filter.finishRegular
        case .foil: L10n.MyCollection.Filter.finishFoil
        case .reverse: L10n.MyCollection.Filter.finishReverse
        }
    }
}

extension MyCollectionCopiesFilter {
    var label: String {
        switch self {
        case .all: L10n.Common.all
        case .single: L10n.MyCollection.Filter.copiesSingle
        case .multiple: L10n.MyCollection.Filter.copiesMultiple
        case .playset: L10n.MyCollection.Filter.copiesPlayset
        }
    }
}

extension MyCollectionPriceFilter {
    var label: String {
        switch self {
        case .all: L10n.Common.all
        case .priced: L10n.MyCollection.Filter.pricePriced
        case .unpriced: L10n.MyCollection.Filter.priceUnpriced
        case .under10: L10n.MyCollection.Filter.priceUnder10
        case .from10To50: L10n.MyCollection.Filter.priceFrom10To50
        case .over50: L10n.MyCollection.Filter.priceOver50
        }
    }
}

extension CardType {
    var myCollectionLabel: String {
        switch self {
        case .pokemon: L10n.MyCollection.Filter.typePokemon
        case .trainer: L10n.MyCollection.Filter.typeTrainer
        case .energy: L10n.MyCollection.Filter.typeEnergy
        case .unknown: L10n.MyCollection.Filter.typeUnknown
        }
    }
}
