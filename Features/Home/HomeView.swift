import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabData

struct HomeView: View {
    @State private var viewModel: HomeViewModel

    init(
        cardRepository: CardRepository,
        database: AppDatabase,
        userProfileRepository: any UserProfileRepository
    ) {
        _viewModel = State(
            initialValue: HomeViewModel(
                cardRepository: cardRepository,
                database: database,
                userProfileRepository: userProfileRepository
            )
        )
    }

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage = viewModel.errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                databaseOverviewSection
                providerSection
                languageSection
                setCoverageSection
                cardTypesSection
                competitiveTagsSection
                energySection
                identitySection
                assetsSection
                problematicSetsSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle(L10n.Home.title)
            .refreshable { await viewModel.load() }
            .task { await viewModel.load() }
            .overlay {
                if viewModel.isLoading, viewModel.cardsCount == 0 {
                    ProgressView()
                }
            }
        }
    }

    // MARK: - Database overview

    private var databaseOverviewSection: some View {
        Section {
            row("Lingua attiva", viewModel.currentLanguage)
            row("Series", viewModel.seriesCount)
            row("Set (lingua corrente)", viewModel.setsCount)
            row("Carte totali (lingua corrente)", viewModel.cardsCount)
            if let sample = viewModel.sampleCardName {
                row("Prima carta", sample)
            }
        } header: {
            Text(verbatim: "Database overview")
        }
    }

    // MARK: - Provider

    @ViewBuilder
    private var providerSection: some View {
        if !viewModel.cardsByProvider.isEmpty {
            Section {
                ForEach(viewModel.cardsByProvider, id: \.0) { provider, cnt in
                    row(provider, cnt)
                }
            } header: {
                Text(verbatim: "Source provider (lingua corrente)")
            }
        }
    }

    // MARK: - Languages

    @ViewBuilder
    private var languageSection: some View {
        if !viewModel.cardsByLanguage.isEmpty {
            Section {
                ForEach(viewModel.cardsByLanguage, id: \.0) { lang, cnt in
                    row(lang, cnt)
                }
            } header: {
                Text(verbatim: "Carte per lingua (intero DB)")
            }
        }
    }

    // MARK: - Set coverage

    private var setCoverageSection: some View {
        Section {
            row("Set con logo", viewModel.setsWithLogoCount)
            row("Set con symbol", viewModel.setsWithSymbolCount)
            row("Set vuoti (0 carte)", viewModel.setsWithZeroCardsCount)
            row("Set count ≠ expected", viewModel.setsWithCountMismatchCount)
        } header: {
            Text(verbatim: "Set coverage")
        } footer: {
            Text(verbatim: "Mismatch: la quantità scaricata non corrisponde a main_set_count del catalog.")
        }
    }

    // MARK: - Card types

    private var cardTypesSection: some View {
        Section {
            row("Pokémon", viewModel.pokemonCount)
            row("Trainer", viewModel.trainerCount)
            row("Energy", viewModel.energyCount)
            row("Tipo unknown", viewModel.unknownTypeCount)
        } header: {
            Text(verbatim: "Tipi carta")
        }
    }

    private var competitiveTagsSection: some View {
        Section {
            row("Con abilità", viewModel.cardsWithAbilitiesCount)
            row("Danno alto", viewModel.highDamageCardsCount)
            row("ACE SPEC", viewModel.aceSpecCount)
            row("Pokémon-ex", viewModel.pokemonExCount)
            row("Mega Pokémon-ex", viewModel.megaPokemonExCount)
        } header: {
            Text(verbatim: "Tag competitivi")
        }
    }

    private var energySection: some View {
        Section {
            row("Basic", viewModel.basicEnergyCount)
            row("Special", viewModel.specialEnergyCount)
            row("Unknown", viewModel.unknownEnergyCount)
        } header: {
            Text(verbatim: "Energy breakdown")
        } footer: {
            Text(verbatim: "Energy 'unknown' suggerisce un mapping incompleto da TCGDex/Malie.")
        }
    }

    private var identitySection: some View {
        Section {
            row("Variant IDs distinct", viewModel.variantCardsCount)
            row("Functional cards distinct", viewModel.functionalCardsCount)
            row("Deck-limit groups distinct", viewModel.deckLimitGroupsCount)
            row("Localized name groups", viewModel.localizedNameGroupsCount)
        } header: {
            Text(verbatim: "Identity & dedup")
        }
    }

    private var assetsSection: some View {
        Section {
            row("Carte con front image", viewModel.cardsWithFrontImageCount)
            row("Carte senza front image", viewModel.cardsWithoutFrontImageCount)
            row("Carte con foil image", viewModel.cardsWithFoilImageCount)
            row("Carte non-energy senza regulation mark", viewModel.cardsWithMissingRegulationMarkCount)
        } header: {
            Text(verbatim: "Asset coverage")
        }
    }

    // MARK: - Problematic sets

    @ViewBuilder
    private var problematicSetsSection: some View {
        let problematic = viewModel.diagnosticSetRows.filter {
            $0.actualCount == 0 || (!$0.hasLogo) || ($0.expectedCount > 0 && $0.actualCount != $0.expectedCount)
        }
        if !problematic.isEmpty {
            Section {
                ForEach(Array(problematic.prefix(50)), id: \.setCode) { setRow in
                    diagnosticRow(setRow)
                }
                if problematic.count > 50 {
                    Text(verbatim: "… e altri \(problematic.count - 50) set con problemi")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(verbatim: "Set con anomalie (\(problematic.count))")
            } footer: {
                Text(verbatim: "Mostra set vuoti, senza logo, o con conteggio carte ≠ atteso.")
            }
        }
    }

    private func diagnosticRow(_ setRow: AppDatabase.DiagnosticSetRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(verbatim: "\(setRow.abbreviation) — \(setRow.setName)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(verbatim: "\(setRow.actualCount)/\(setRow.expectedCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(badgeColor(actual: setRow.actualCount, expected: setRow.expectedCount))
            }
            HStack(spacing: 6) {
                Text(verbatim: setRow.seriesID).font(.caption2)
                Text(verbatim: setRow.setCode).font(.caption2.monospaced())
                if !setRow.hasLogo { tag("no-logo", color: .orange) }
                if !setRow.hasSymbol { tag("no-symbol", color: .orange) }
                if setRow.actualCount == 0 { tag("empty", color: .red) }
            }
            .foregroundStyle(.secondary)
        }
    }

    private func badgeColor(actual: Int, expected: Int) -> Color {
        if actual == 0 { return .red }
        if expected > 0, actual != expected { return .orange }
        return .secondary
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(verbatim: text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    // MARK: - Row helpers

    private func row(_ title: String, _ value: Int) -> some View {
        HStack {
            Text(verbatim: title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value, format: .number)
                .fontWeight(.semibold)
                .monospacedDigit()
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(verbatim: title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(verbatim: value)
                .fontWeight(.semibold)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}
