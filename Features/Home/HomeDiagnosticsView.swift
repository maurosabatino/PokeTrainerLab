import SwiftUI
import PokeTrainerLabDesignSystem

struct HomeDiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: HomeViewModel
    var body: some View {
        NavigationStack {
            List {
                if let diagnostics = viewModel.diagnostics {
                    Section {
                        row("Lingua attiva", viewModel.currentLanguage)
                        row("Series", diagnostics.seriesCount)
                        row("Set (lingua corrente)", diagnostics.setsCount)
                        row("Carte totali (lingua corrente)", diagnostics.cardsCount)
                    } header: {
                        Text(verbatim: "Database overview")
                    }

                    Section {
                        row("Set con logo", diagnostics.setsWithLogoCount)
                        row("Set con symbol", diagnostics.setsWithSymbolCount)
                        row("Set vuoti (0 carte)", diagnostics.setsWithZeroCardsCount)
                        row("Set count ≠ expected", diagnostics.setsWithCountMismatchCount)
                    } header: {
                        Text(verbatim: "Set coverage")
                    }

                    Section {
                        ForEach(diagnostics.cardsByProvider.sorted { $0.key < $1.key }, id: \.0) { provider, cnt in
                            row(provider, cnt)
                        }
                    } header: {
                        Text(verbatim: "Source provider (lingua corrente)")
                    }
                } else if let error = viewModel.diagnosticsErrorMessage {
                    Text(error)
                } else {
                    PTLSkeletonCard()
                        .accessibilityLabel(L10n.Common.loading)
                }
            }
            .listStyle(.insetGrouped)
            .task { await viewModel.loadDiagnostics() }
            .navigationTitle("Diagnostica DB")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.close) {
                        dismiss()
                    }
                }
            }
        }
    }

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
        }
    }
}
