import SwiftUI

struct HomeDiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: HomeViewModel
    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("Lingua attiva", viewModel.currentLanguage)
                    row("Series", viewModel.seriesCount)
                    row("Set (lingua corrente)", viewModel.setsCount)
                    row("Carte totali (lingua corrente)", viewModel.cardsCount)
                } header: {
                    Text(verbatim: "Database overview")
                }

                Section {
                    row("Set con logo", viewModel.setsWithLogoCount)
                    row("Set con symbol", viewModel.setsWithSymbolCount)
                    row("Set vuoti (0 carte)", viewModel.setsWithZeroCardsCount)
                    row("Set count ≠ expected", viewModel.setsWithCountMismatchCount)
                } header: {
                    Text(verbatim: "Set coverage")
                }

                Section {
                    ForEach(viewModel.cardsByProvider, id: \.0) { provider, cnt in
                        row(provider, cnt)
                    }
                } header: {
                    Text(verbatim: "Source provider (lingua corrente)")
                }
            }
            .listStyle(.insetGrouped)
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
