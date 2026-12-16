import SwiftUI

struct DeckListView: View {
    @Environment(ProfileStore.self) private var store
    @State private var showingNewDeck = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                GlassPanel(cornerRadius: 32) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Studio mazzi")
                            .font(.largeTitle.weight(.black))
                            .foregroundStyle(ClayTheme.ink)
                        Text("Costruisci, controlla e salva le tue liste Pokémon TCG in locale.")
                            .font(.subheadline)
                            .foregroundStyle(ClayTheme.muted)

                        Button {
                            showingNewDeck = true
                        } label: {
                            Label("Nuovo mazzo", systemImage: "plus.circle.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(ClayTheme.blush)
                        .padding(.top, 4)
                    }
                }

                LazyVStack(spacing: 14) {
                    ForEach(store.profile.decks) { deck in
                        NavigationLink(value: deck.id) {
                            DeckRow(deck: deck)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                if let index = store.profile.decks.firstIndex(where: { $0.id == deck.id }) {
                                    store.deleteDecks(at: IndexSet(integer: index))
                                }
                            } label: {
                                Label("Elimina", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .background(ClayPageBackground())
        .navigationTitle("Mazzi")
        .toolbarTitleDisplayMode(.inline)
        .navigationDestination(for: Deck.ID.self) { deckID in
            if let deck = store.profile.decks.first(where: { $0.id == deckID }) {
                DeckDetailView(deckID: deck.id)
            } else {
                ContentUnavailableView("Mazzo non trovato", systemImage: "rectangle.stack.badge.minus")
            }
        }
        .toolbar {
            Button {
                showingNewDeck = true
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("Crea mazzo")
        }
        .sheet(isPresented: $showingNewDeck) {
            NewDeckWizardView()
        }
    }
}

struct DeckRow: View {
    let deck: Deck

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(deck.name)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(ClayTheme.ink)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(deck.totalCards)/60")
                        .font(.title3.monospacedDigit().weight(.black))
                        .foregroundStyle(deck.validation.isLegal ? ClayTheme.mint : ClayTheme.blush)
                    Text(deck.validation.statusText)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(ClayTheme.muted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            ProgressView(value: min(Double(deck.totalCards), 60), total: 60)
                .tint(deck.validation.isLegal ? ClayTheme.mint : ClayTheme.blush)

            HStack(spacing: 12) {
                Label("\(deck.pokemonCount)", systemImage: "bolt.heart.fill")
                Label("\(deck.trainerCount)", systemImage: "figure.run")
                Label("\(deck.energyCount)", systemImage: "sparkles")
                Spacer()
                Text("\(max(60 - deck.totalCards, 0)) mancanti")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(ClayTheme.muted)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .clayGlass(
            tint: deck.validation.isLegal ? ClayTheme.mint.opacity(0.14) : ClayTheme.apricot.opacity(0.14),
            cornerRadius: 28,
            interactive: true
        )
    }
}

struct NewDeckWizardView: View {
    @Environment(ProfileStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var step = 0
    @State private var name = ""
    @State private var strategy = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { index in
                        Capsule()
                            .fill(index <= step ? ClayTheme.blush : ClayTheme.muted.opacity(0.18))
                            .frame(height: 6)
                    }
                }

                Group {
                    switch step {
                    case 0:
                        WizardStep(title: "Nome del mazzo", subtitle: "Partiamo da un nome chiaro: archetipo, Pokémon principale o idea.")
                        TextField("Es. Charizard Fuoco", text: $name)
                            .textFieldStyle(.roundedBorder)
                    case 1:
                        WizardStep(title: "Strategia", subtitle: "Aggiungi un promemoria: tipo, obiettivo, combo o stile di gioco.")
                        TextEditor(text: $strategy)
                            .frame(minHeight: 150)
                            .padding(10)
                            .background(.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    default:
                        WizardStep(title: "Pronto", subtitle: "Il mazzo nasce vuoto: lo riempirai dal catalogo carte e vedrai subito conteggi e regole.")
                        GlassPanel {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(name.isEmpty ? "Nuovo mazzo" : name)
                                    .font(.title3.weight(.black))
                                    .foregroundStyle(ClayTheme.ink)
                                Text(strategy.isEmpty ? "Nessuna strategia indicata." : strategy)
                                    .font(.footnote)
                                    .foregroundStyle(ClayTheme.muted)
                                Label("0/60 carte", systemImage: "rectangle.stack.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(ClayTheme.blush)
                            }
                        }
                    }
                }

                Spacer()

                HStack {
                    if step > 0 {
                        Button {
                            withAnimation(.snappy) { step -= 1 }
                        } label: {
                            Label("Indietro", systemImage: "chevron.left")
                        }
                    }

                    Spacer()

                    Button {
                        if step < 2 {
                            withAnimation(.snappy) { step += 1 }
                        } else {
                            store.createDeck(named: name, notes: strategy)
                            dismiss()
                        }
                    } label: {
                        Label(step < 2 ? "Avanti" : "Crea", systemImage: step < 2 ? "chevron.right" : "checkmark.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ClayTheme.blush)
                    .disabled(step == 0 && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding()
            .background(ClayPageBackground())
            .navigationTitle("Nuovo mazzo")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct WizardStep: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.largeTitle.weight(.black))
                .foregroundStyle(ClayTheme.ink)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(ClayTheme.muted)
        }
    }
}
