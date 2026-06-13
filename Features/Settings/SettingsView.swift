import SwiftUI

struct SettingsView: View {
    let syncStateRepository: SyncStateRepository
    let imageCache: ImageDiskCache?
    let onDatabaseReset: () throws -> Void
    let onResyncRequested: () -> Void

    @State private var showAlreadyUpdatedAlert = false
    @State private var showDatabaseResetConfirmation = false
    @State private var showImageCacheClearConfirmation = false
    @State private var cachedImageCount = 0
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Database") {
                    Button("Aggiorna database") {
                        handleDatabaseUpdate()
                    }
                    .foregroundStyle(PTLColors.binderBlue)

                    if let version = syncStateRepository.syncedVersion {
                        LabeledContent("Versione database", value: "\(version)")
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
                    }
                }

                Section("Debug") {
                    LabeledContent("Immagini in cache", value: "\(cachedImageCount)")
                        .foregroundStyle(PTLColors.secondaryText)

                    Button("Svuota cache immagini", role: .destructive) {
                        showImageCacheClearConfirmation = true
                    }

                    Button("Reset totale database", role: .destructive) {
                        showDatabaseResetConfirmation = true
                    }
                }
            }
            .navigationTitle("Impostazioni")
            .onAppear {
                cachedImageCount = imageCache?.cachedCount ?? 0
            }
            .alert("Database aggiornato", isPresented: $showAlreadyUpdatedAlert) {
                Button("OK") {}
            } message: {
                Text("Il database è già aggiornato alla versione corrente.")
            }
            .alert("Errore", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .confirmationDialog(
                "Svuota cache immagini",
                isPresented: $showImageCacheClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("Svuota", role: .destructive) {
                    handleImageCacheClear()
                }
            } message: {
                Text("Tutte le immagini scaricate verranno eliminate e riscaricate al prossimo utilizzo.")
            }
            .confirmationDialog(
                "Reset database",
                isPresented: $showDatabaseResetConfirmation,
                titleVisibility: .visible
            ) {
                Button("Reset e risincronizza", role: .destructive) {
                    handleDatabaseReset()
                }
            } message: {
                Text("Tutte le carte nel database verranno eliminate e riscaricate. L'operazione non può essere annullata.")
            }
        }
    }

    private func handleDatabaseUpdate() {
        let bundleVersion = loadBundleVersion()
        if let saved = syncStateRepository.syncedVersion, saved >= bundleVersion {
            showAlreadyUpdatedAlert = true
        } else {
            syncStateRepository.resetSync()
            onResyncRequested()
        }
    }

    private func handleImageCacheClear() {
        do {
            try imageCache?.clearCache()
            cachedImageCount = imageCache?.cachedCount ?? 0
        } catch {
            errorMessage = "Impossibile svuotare la cache: \(error.localizedDescription)"
        }
    }

    private func handleDatabaseReset() {
        do {
            try onDatabaseReset()
        } catch {
            errorMessage = "Impossibile resettare il database: \(error.localizedDescription)"
        }
    }

    private func loadBundleVersion() -> Int {
        guard let url = Bundle.main.url(forResource: "sets_metadata", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(SetMetadataCatalogDTO.self, from: data)
        else { return 0 }
        return catalog.version
    }
}

#Preview {
    SettingsView(
        syncStateRepository: UserDefaultsSyncStateRepository(
            defaults: UserDefaults(suiteName: "preview") ?? .standard
        ),
        imageCache: nil,
        onDatabaseReset: {},
        onResyncRequested: {}
    )
}
