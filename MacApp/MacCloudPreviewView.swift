import SwiftUI
import PokeTrainerLabData

struct MacCloudPreviewView: View {
    let model: MacWorkspaceModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmImport = false
    @State private var confirmNormalization = false
    @State private var confirmSync = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("iCloud · Mazzi e collezione", systemImage: "icloud.and.arrow.down").font(.title2.bold())
            Text("Stesso container dell’iPhone, ambiente Development. L’anteprima non modifica iCloud. La sincronizzazione è manuale e va attivata esplicitamente.")
                .foregroundStyle(.secondary)
            if model.cloudBusy {
                ProgressView("Lettura e confronto…")
            }
            if let error = model.cloudError {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            if let count = model.normalizedCloudAliasCount {
                Label("Alias normalizzati in iCloud: \(count)", systemImage: "checkmark.circle").foregroundStyle(.green)
            }
            if let result = model.cloudResult {
                Label("Importate \(result.insertedDecks) liste e \(result.insertedOwnership) varianti mancanti sul Mac.", systemImage: "checkmark.circle")
                    .foregroundStyle(.green)
            }
            if let report = model.cloudPlan?.report {
                Grid(alignment: .leading, horizontalSpacing: 30, verticalSpacing: 10) {
                    GridRow { Text("Dato").font(.headline); Text("iCloud").font(.headline); Text("Mac").font(.headline) }
                    Divider()
                    GridRow { Text("Mazzi"); Text(report.remoteDecks.formatted()); Text(report.localDecks.formatted()) }
                    GridRow { Text("Varianti possedute"); Text(report.remoteOwnershipVariants.formatted()); Text(report.localOwnershipVariants.formatted()) }
                    GridRow { Text("Copie"); Text(report.remoteCopies.formatted()); Text(report.localCopies.formatted()) }
                }.monospacedDigit().padding(15).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                LabeledContent("Record identici", value: (report.matchingDecks + report.matchingOwnership).formatted())
                LabeledContent("Conflitti preservati", value: (report.mismatchedDecks + report.mismatchedOwnership).formatted())
                LabeledContent("Record solo Mac", value: (report.localOnlyDecks + report.localOnlyOwnership).formatted())
                LabeledContent("Alias storici consolidati nel confronto", value: report.legacyOwnershipAliases.formatted())
                LabeledContent("Varianti Dex ricostruibili", value: report.reconstructedVariants.formatted())
                LabeledContent("Varianti cloud non presenti nel catalogo", value: report.unknownCatalogVariants.formatted())
                LabeledContent("Record non validi", value: report.invalidRecords.formatted())
                LabeledContent("Cancellazioni cloud ignorate", value: report.tombstones.formatted())
                if !report.otherLiveRecords.isEmpty {
                    LabeledContent("Altri record non importati", value: report.otherLiveRecords.values.reduce(0, +).formatted())
                }
                Text("La copia locale aggiunge soltanto \(report.importableDecks) mazzi e \(report.importableOwnership) varianti mancanti (\(report.importableCopies) copie). Non sostituisce dati esistenti.")
                    .font(.subheadline)
            } else if !model.cloudBusy {
                Text("Premi Verifica iCloud per confrontare i dati senza modificarli.").foregroundStyle(.secondary)
            }
            Divider()
            Text(model.cloudSyncStatusText).font(.subheadline)
            HStack {
                if model.cloudSyncEnabled {
                    Button("Sincronizza ora", systemImage: "arrow.triangle.2.circlepath") { Task { await model.syncCloudUserData() } }
                        .buttonStyle(.borderedProminent).disabled(model.cloudBusy || model.cloudSyncStatus == .syncing)
                    Button("Disattiva sincronizzazione") { Task { await model.syncCloudUserData(enable: false) } }.disabled(model.cloudBusy)
                } else {
                    Button("Attiva sincronizzazione") { confirmSync = true }.buttonStyle(.borderedProminent)
                        .disabled(model.cloudBusy || !model.cloudCanEnableSync)
                }
            }
            HStack {
                Button("Chiudi") { dismiss() }.disabled(model.cloudBusy)
                Spacer()
                Button("Verifica iCloud", systemImage: "arrow.clockwise") {
                    Task { await model.prepareCloudPreview() }
                }.disabled(model.cloudBusy)
                if let report = model.cloudPlan?.report {
                    if report.legacyOwnershipAliases > 0 && report.mismatchedOwnership == 0 && report.importableOwnership == 0 {
                        Button("Normalizza alias iCloud") { confirmNormalization = true }.disabled(model.cloudBusy)
                    }
                    Button("Copia mancanti sul Mac") { confirmImport = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.cloudBusy || (report.importableDecks == 0 && report.importableOwnership == 0 && report.reconstructedVariants == 0))
                }
            }
        }
        .padding(24).frame(width: 550)
        .confirmationDialog("Copiare solo i record mancanti in locale?", isPresented: $confirmImport) {
            Button("Copia sul Mac") { Task { await model.importCloudMissing() } }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Le copie esistenti sul Mac restano intatte. iCloud non viene modificato.") }
        .confirmationDialog("Normalizzare le identità storiche in iCloud?", isPresented: $confirmNormalization) {
            Button("Normalizza alias") { Task { await model.normalizeCloudOwnershipAliases() } }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Solo i duplicati comprovati dal catalogo vengono consolidati, se le quantità per lingua coincidono. Mazzi e altri record non cambiano.") }
        .confirmationDialog("Attivare la sincronizzazione bidirezionale?", isPresented: $confirmSync) {
            Button("Attiva mazzi e collezione") { Task { await model.syncCloudUserData(enable: true) } }
            Button("Annulla", role: .cancel) {}
        } message: { Text("La prima sincronizzazione verifica che i dati coincidano e non carica nulla. Le modifiche successive saranno inviate e ricevute automaticamente; Sincronizza ora resta disponibile. Profilo e altri dati non sono inclusi.") }
    }
}
