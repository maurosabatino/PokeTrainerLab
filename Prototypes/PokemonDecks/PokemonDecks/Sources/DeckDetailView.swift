import SwiftUI

struct DeckDetailView: View {
    @Environment(ProfileStore.self) private var store
    let deckID: Deck.ID

    private var deck: Deck? {
        store.profile.decks.first { $0.id == deckID }
    }

    var body: some View {
        Group {
            if let deck {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        DeckRuleSummary(deck: deck)

                        if deck.cards.isEmpty {
                            ContentUnavailableView(
                                "Nessuna carta",
                                systemImage: "rectangle.stack.badge.plus",
                                description: Text("Apri il tab Carte per cercare su TCGdex e aggiungere carte a questo mazzo.")
                            )
                            .frame(maxWidth: .infinity)
                            .padding(.top, 36)
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(deck.cards) { entry in
                                    DeckCardRow(deckID: deck.id, entry: entry)
                                }
                            }
                        }
                    }
                    .padding()
                }
                .background(ClayPageBackground())
                .navigationTitle(deck.name)
                .navigationBarTitleDisplayMode(.inline)
            } else {
                ContentUnavailableView("Mazzo non trovato", systemImage: "rectangle.stack.badge.minus")
            }
        }
    }
}

struct DeckRuleSummary: View {
    let deck: Deck

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(deck.validation.isLegal ? "Pronto per giocare" : "In costruzione")
                        .font(.title3.weight(.black))
                        .foregroundStyle(ClayTheme.ink)
                    Text("Regole Costruito: 60 carte esatte, almeno 1 Pokémon Base, massimo 4 copie per nome eccetto Energie Base.")
                        .font(.footnote)
                        .foregroundStyle(ClayTheme.muted)
                }
                Spacer()
                Image(systemName: deck.validation.isLegal ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(deck.validation.isLegal ? ClayTheme.mint : ClayTheme.blush)
            }

            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    RuleBadge(title: "Totale", value: "\(deck.totalCards)/60", systemImage: "number", tint: ClayTheme.sky)
                    RuleBadge(title: "Pokémon", value: "\(deck.pokemonCount)", systemImage: "bolt.heart.fill", tint: ClayTheme.blush)
                }
                GridRow {
                    RuleBadge(title: "Allenatore", value: "\(deck.trainerCount)", systemImage: "figure.run", tint: ClayTheme.mint)
                    RuleBadge(title: "Energia", value: "\(deck.energyCount)", systemImage: "sparkles", tint: ClayTheme.apricot)
                }
            }

            if !deck.validation.isLegal {
                VStack(alignment: .leading, spacing: 6) {
                    if !deck.validation.hasExactlySixty {
                        Label(deck.validation.statusText, systemImage: "circle.dashed")
                    }
                    if !deck.validation.hasBasicPokemon {
                        Label("Serve almeno un Pokémon Base.", systemImage: "bolt.heart")
                    }
                    ForEach(deck.validation.copyLimitViolations, id: \.self) { violation in
                        Label("Limite 4 copie superato: \(violation)", systemImage: "square.stack.3d.up.trianglebadge.exclamationmark")
                    }
                    ForEach(deck.validation.radiantViolations, id: \.self) { violation in
                        Label("Solo un Pokémon Lucente/Radiant: \(violation)", systemImage: "sparkle.magnifyingglass")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.orange)
            }
        }
        .padding(18)
        .clayGlass(tint: ClayTheme.lilac.opacity(0.12), cornerRadius: 32)
    }
}

struct DeckCardRow: View {
    @Environment(ProfileStore.self) private var store
    let deckID: Deck.ID
    let entry: DeckCard

    var body: some View {
        HStack(spacing: 12) {
            CardThumb(url: entry.card.highImageURL)
                .frame(width: 58, height: 80)

            VStack(alignment: .leading, spacing: 4) {
                Text(entry.card.name)
                    .font(.headline)
                Text(entry.card.displaySet)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    if let category = entry.card.category {
                        Text(category)
                    }
                    if entry.card.legal?.standard == true {
                        Text("Standard")
                    }
                    if entry.card.isBasicEnergy {
                        Text("Energia Base")
                    }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            }

            Spacer()

            Stepper(value: Binding(
                get: { entry.quantity },
                set: { store.setQuantity(cardID: entry.card.id, quantity: $0, in: deckID) }
            ), in: 0...59) {
                Text("x\(entry.quantity)")
                    .font(.headline.monospacedDigit())
                    .frame(minWidth: 34, alignment: .trailing)
            }
            .labelsHidden()
        }
        .padding(14)
        .clayGlass(tint: ClayTheme.paper.opacity(0.26), cornerRadius: 24, interactive: true)
        .contextMenu {
            Button(role: .destructive) {
                store.remove(cardID: entry.card.id, from: deckID)
            } label: {
                Label("Rimuovi", systemImage: "trash")
            }
        }
    }
}
