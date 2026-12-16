import SwiftUI

struct ProfileView: View {
    @Environment(ProfileStore.self) private var store
    @State private var displayName = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                GlassPanel(cornerRadius: 32) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Profilo locale")
                            .font(.largeTitle.weight(.black))
                            .foregroundStyle(ClayTheme.ink)
                        Text("I mazzi restano sul dispositivo e vengono salvati come archivio locale.")
                            .font(.subheadline)
                            .foregroundStyle(ClayTheme.muted)

                        TextField("Nome", text: $displayName)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(saveName)

                        Button {
                            saveName()
                        } label: {
                            Label("Salva nome", systemImage: "checkmark.circle.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(ClayTheme.mint)
                    }
                }

                GlassPanel {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Archivio")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(ClayTheme.ink)
                        ProfileMetric(title: "Mazzi salvati", value: "\(store.profile.decks.count)", symbol: "rectangle.stack.fill", tint: ClayTheme.sky)
                        ProfileMetric(title: "Carte totali", value: "\(store.profile.decks.reduce(0) { $0 + $1.totalCards })", symbol: "sparkles.rectangle.stack.fill", tint: ClayTheme.apricot)
                    }
                }

                GlassPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Fonti")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(ClayTheme.ink)
                        LinkRow(title: "TCGdex API", url: "https://tcgdex.dev/it")
                        LinkRow(title: "Malie reference", url: "https://malie.io/static/index.html")
                        LinkRow(title: "Regole mazzo Pokémon", url: "https://www.pokemon.com/us/features/designing-a-deck-from-scratch")
                    }
                }
            }
            .padding()
        }
        .background(ClayPageBackground())
        .navigationTitle("Profilo")
        .toolbarTitleDisplayMode(.inline)
        .onAppear {
            displayName = store.profile.displayName
        }
    }

    private func saveName() {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.profile.displayName = trimmed
        store.save()
    }
}

struct ProfileMetric: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 30)
            Text(title)
                .foregroundStyle(ClayTheme.muted)
            Spacer()
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(ClayTheme.ink)
        }
    }
}

struct LinkRow: View {
    let title: String
    let url: String

    var body: some View {
        Link(destination: URL(string: url)!) {
            HStack {
                Text(title)
                    .foregroundStyle(ClayTheme.ink)
                Spacer()
                Image(systemName: "arrow.up.right.circle.fill")
                    .foregroundStyle(ClayTheme.lilac)
            }
        }
    }
}
