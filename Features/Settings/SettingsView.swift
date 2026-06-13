import SwiftUI

struct SettingsView: View {
    let syncStateRepository: SyncStateRepository
    let onResyncRequested: () -> Void

    @State private var showAlreadyUpdatedAlert = false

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
            }
            .navigationTitle("Impostazioni")
            .alert("Database aggiornato", isPresented: $showAlreadyUpdatedAlert) {
                Button("OK") {}
            } message: {
                Text("Il database è già aggiornato alla versione corrente.")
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
        syncStateRepository: UserDefaultsSyncStateRepository(defaults: UserDefaults(suiteName: "preview") ?? .standard),
        onResyncRequested: {}
    )
}
