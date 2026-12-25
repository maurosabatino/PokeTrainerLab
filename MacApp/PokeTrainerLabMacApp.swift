import SwiftUI

@main
struct PokeTrainerLabMacApp: App {
    @NSApplicationDelegateAdaptor(MacUserDataPushDelegate.self) private var pushDelegate
    @State private var appearance = AppAppearance()
    @AppStorage("mac.appearanceMode") private var appearanceMode = "system"
    var body: some Scene {
        Window("Poké TrainerLab", id: "workspace") {
            AppThemeEnvironment(appearance: appearance) {
                MacWorkspaceView(pushDelegate: pushDelegate).frame(minWidth: 950, minHeight: 620)
            }
            .preferredColorScheme(appearanceMode == "dark" ? .dark : appearanceMode == "light" ? .light : nil)
        }
        .defaultSize(width: 1420, height: 900)
        .windowResizability(.contentMinSize)
        Settings {
            MacSettings(appearance: appearance)
        }
    }
}

private struct MacSettings: View {
    @Bindable var appearance: AppAppearance
    @AppStorage("mac.appearanceMode") private var appearanceMode = "system"
    @AppStorage("mac.grayMissing") private var grayMissing = false
    @AppStorage("mac.cardmarketEnabled") private var cardmarketEnabled = true
    var body: some View {
        Form {
            Section("Aspetto") {
                Picker("Tema", selection: $appearance.theme) {
                    ForEach(AppTheme.allCases, id: \.self) { theme in
                        Label(theme.name, systemImage: theme.systemImage).tag(theme)
                    }
                }
                Picker("Modalità", selection: $appearanceMode) {
                    Text("Sistema").tag("system"); Text("Chiara").tag("light"); Text("Scura").tag("dark")
                }
                Toggle("Mostra carte mancanti in grigio", isOn: $grayMissing)
            }
            Section("Mercato") {
                Toggle("Abilita prezzi Cardmarket", isOn: $cardmarketEnabled)
            }
            Section("Archivio") {
                Label("Dati locali separati da iPhone", systemImage: "externaldrive")
                Text("Apri Home → iCloud per gestire la sincronizzazione automatica di mazzi e collezione.").font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped).frame(width: 480).padding(10)
    }
}
