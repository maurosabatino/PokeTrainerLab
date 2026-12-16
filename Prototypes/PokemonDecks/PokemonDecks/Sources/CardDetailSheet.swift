import SwiftUI

extension String: @retroactive Identifiable {
    public var id: String { self }
}

struct CardDetailSheet: View {
    @Environment(TCGDexClient.self) private var client
    @Environment(ProfileStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let cardID: String

    @State private var card: PokemonCard?
    @State private var state: LoadState = .idle
    @State private var quantity = 1
    @State private var selectedDeckID: Deck.ID?

    private var selectedDeck: Deck? {
        guard let selectedDeckID else { return nil }
        return store.profile.decks.first { $0.id == selectedDeckID }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(card?.name ?? "Carta")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Chiudi") { dismiss() }
                    }
                }
        }
        .task {
            selectedDeckID = store.profile.decks.first?.id
            await load()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .idle, .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView("Carta non disponibile", systemImage: "exclamationmark.triangle", description: Text(message))
        case .loaded:
            if let card {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        CardDetailHero(card: card)
                        CardPrimaryFacts(card: card)

                        GlassPanel {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Aggiungi al mazzo")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(ClayTheme.ink)

                                Picker("Mazzo", selection: Binding(
                                    get: { selectedDeckID ?? store.profile.decks.first?.id },
                                    set: { selectedDeckID = $0 }
                                )) {
                                    ForEach(store.profile.decks) { deck in
                                        Text(deck.name).tag(Optional(deck.id))
                                    }
                                }
                                .pickerStyle(.menu)

                                if let selectedDeck {
                                    DeckQuantitySummary(deck: selectedDeck, card: card, addingQuantity: quantity)
                                }

                                Stepper(value: $quantity, in: 1...59) {
                                    Text("Quantità: \(quantity)")
                                        .font(.body.monospacedDigit())
                                }

                                Button {
                                    if let selectedDeckID {
                                        store.add(card: card, quantity: quantity, to: selectedDeckID)
                                        dismiss()
                                    }
                                } label: {
                                    Label("Aggiungi", systemImage: "plus.circle.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(ClayTheme.blush)
                                .disabled(selectedDeckID == nil)
                            }
                        }

                        if let abilities = card.abilities, !abilities.isEmpty {
                            CardInfoSection(title: "Abilità", symbol: "sparkle.magnifyingglass") {
                                VStack(spacing: 10) {
                                    ForEach(abilities.indices, id: \.self) { index in
                                        AbilityView(ability: abilities[index])
                                    }
                                }
                            }
                        }

                        if let attacks = card.attacks, !attacks.isEmpty {
                            CardInfoSection(title: "Attacchi", symbol: "burst.fill") {
                                VStack(spacing: 10) {
                                    ForEach(attacks.indices, id: \.self) { index in
                                        AttackView(attack: attacks[index])
                                    }
                                }
                            }
                        }

                        CardBattleInfo(card: card)

                        GlassPanel {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Regole rilevanti")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(ClayTheme.ink)
                                RuleLine(isOK: true, text: card.isBasicEnergy ? "Energia Base: esclusa dal limite di 4 copie." : "Limite generale: massimo 4 copie con lo stesso nome.")
                                RuleLine(isOK: !card.isRadiantPokemon, text: card.isRadiantPokemon ? "Pokémon Lucente/Radiant: massimo 1 nel mazzo." : "Nessun limite speciale Radiant rilevato.")
                                RuleLine(isOK: card.legal?.standard == true, text: card.legal?.standard == true ? "Legale in Standard secondo TCGdex." : "Non indicata come Standard da TCGdex.")
                            }
                        }

                        CardPrintInfo(card: card)
                    }
                    .padding()
                }
                .background(ClayPageBackground())
            }
        }
    }

    private func load() async {
        state = .loading
        do {
            card = try await client.card(id: cardID)
            state = .loaded
        } catch is CancellationError {
            return
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

struct CardDetailHero: View {
    let card: PokemonCard

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            CardThumb(url: card.highImageURL)
                .frame(width: 148, height: 206)
                .shadow(color: ClayTheme.ink.opacity(0.20), radius: 18, x: 0, y: 12)

            VStack(alignment: .leading, spacing: 10) {
                Text(card.name)
                    .font(.title2.weight(.black))
                    .foregroundStyle(ClayTheme.ink)
                Text(card.displaySet)
                    .font(.subheadline)
                    .foregroundStyle(ClayTheme.muted)

                if let description = card.description {
                    Text(description)
                        .font(.footnote)
                        .foregroundStyle(ClayTheme.muted)
                        .lineLimit(5)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .clayGlass(tint: ClayTheme.sky.opacity(0.14), cornerRadius: 32)
    }
}

struct CardPrimaryFacts: View {
    let card: PokemonCard

    var body: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                FactTile(title: "Categoria", value: card.category ?? "-", symbol: "tag.fill", tint: ClayTheme.lilac)
                FactTile(title: "HP", value: card.hp.map(String.init) ?? "-", symbol: "heart.fill", tint: ClayTheme.blush)
            }
            GridRow {
                FactTile(title: "Tipo", value: card.types?.joined(separator: ", ") ?? card.energyType ?? "-", symbol: "circle.hexagongrid.fill", tint: ClayTheme.mint)
                FactTile(title: "Stadio", value: card.stage ?? "-", symbol: "arrow.up.forward.circle.fill", tint: ClayTheme.apricot)
            }
            GridRow {
                FactTile(title: "Rarità", value: card.rarity ?? "-", symbol: "sparkles", tint: ClayTheme.sky)
                FactTile(title: "Regola", value: card.regulationMark ?? "-", symbol: "seal.fill", tint: ClayTheme.blush)
            }
        }
    }
}

struct FactTile: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            Text(value)
                .font(.headline.weight(.black))
                .foregroundStyle(ClayTheme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(ClayTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .clayGlass(tint: tint.opacity(0.12), cornerRadius: 20)
    }
}

struct DeckQuantitySummary: View {
    let deck: Deck
    let card: PokemonCard
    let addingQuantity: Int

    private var currentCopies: Int {
        deck.cards.first { $0.card.id == card.id }?.quantity ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("\(deck.totalCards)/60 nel mazzo", systemImage: "rectangle.stack.fill")
                Spacer()
                Text("+\(addingQuantity) -> \(min(deck.totalCards + addingQuantity, 99))/60")
                    .font(.caption.monospacedDigit().weight(.bold))
            }
            HStack {
                Label("\(currentCopies) copie già presenti", systemImage: "number.square.fill")
                Spacer()
                Text("\(currentCopies + addingQuantity) dopo")
                    .font(.caption.monospacedDigit().weight(.bold))
            }
        }
        .font(.caption)
        .foregroundStyle(ClayTheme.muted)
        .padding(12)
        .background(.white.opacity(0.38), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct CardInfoSection<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: Content

    var body: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                Label(title, systemImage: symbol)
                    .font(.headline.weight(.black))
                    .foregroundStyle(ClayTheme.ink)
                content
            }
        }
    }
}

struct AbilityView: View {
    let ability: CardAbility

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ability.name ?? ability.type ?? "Abilità")
                .font(.subheadline.weight(.black))
                .foregroundStyle(ClayTheme.ink)
            if let effect = ability.effect {
                Text(effect)
                    .font(.footnote)
                    .foregroundStyle(ClayTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.white.opacity(0.34), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct AttackView: View {
    let attack: CardAttack

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(attack.name ?? "Attacco")
                    .font(.subheadline.weight(.black))
                    .foregroundStyle(ClayTheme.ink)
                Spacer()
                if let damage = attack.damage?.value, !damage.isEmpty {
                    Text(damage)
                        .font(.headline.monospacedDigit().weight(.black))
                        .foregroundStyle(ClayTheme.blush)
                }
            }

            if let cost = attack.cost, !cost.isEmpty {
                HStack(spacing: 5) {
                    ForEach(cost.indices, id: \.self) { index in
                        Text(cost[index].prefix(1))
                            .font(.caption2.weight(.black))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(ClayTheme.ink.opacity(0.68), in: Circle())
                    }
                }
            }

            if let effect = attack.effect {
                Text(effect)
                    .font(.footnote)
                    .foregroundStyle(ClayTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.white.opacity(0.34), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct CardBattleInfo: View {
    let card: PokemonCard

    var body: some View {
        CardInfoSection(title: "Battaglia", symbol: "shield.lefthalf.filled") {
            VStack(alignment: .leading, spacing: 8) {
                if let weaknesses = card.weaknesses, !weaknesses.isEmpty {
                    BattleLine(title: "Debolezza", value: weaknesses.map { "\($0.type ?? "-") \($0.value ?? "")" }.joined(separator: ", "), tint: ClayTheme.blush)
                }
                if let resistances = card.resistances, !resistances.isEmpty {
                    BattleLine(title: "Resistenza", value: resistances.map { "\($0.type ?? "-") \($0.value ?? "")" }.joined(separator: ", "), tint: ClayTheme.mint)
                }
                if let retreat = card.retreat {
                    BattleLine(title: "Ritirata", value: "\(retreat)", tint: ClayTheme.apricot)
                }
                if card.weaknesses?.isEmpty != false && card.resistances?.isEmpty != false && card.retreat == nil {
                    Text("Nessuna informazione battaglia specifica per questa carta.")
                        .font(.footnote)
                        .foregroundStyle(ClayTheme.muted)
                }
            }
        }
    }
}

struct BattleLine: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        HStack {
            Text(title)
                .foregroundStyle(ClayTheme.muted)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.black))
                .foregroundStyle(tint)
        }
        .font(.footnote)
    }
}

struct CardPrintInfo: View {
    let card: PokemonCard

    var body: some View {
        CardInfoSection(title: "Stampa e mercato", symbol: "doc.text.image.fill") {
            VStack(alignment: .leading, spacing: 8) {
                if let illustrator = card.illustrator {
                    BattleLine(title: "Illustratore", value: illustrator, tint: ClayTheme.lilac)
                }
                if let trend = card.pricing?.cardmarket?.trend {
                    BattleLine(title: "Cardmarket trend", value: String(format: "%.2f EUR", trend), tint: ClayTheme.mint)
                }
                if let variants = card.variants {
                    Text([
                        variants.normal == true ? "Normale" : nil,
                        variants.holo == true ? "Holo" : nil,
                        variants.reverse == true ? "Reverse" : nil,
                        variants.firstEdition == true ? "1a ed." : nil,
                        variants.wPromo == true ? "Promo" : nil
                    ].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ClayTheme.muted)
                }
            }
        }
    }
}

struct RuleLine: View {
    let isOK: Bool
    let text: String

    var body: some View {
        Label(text, systemImage: isOK ? "checkmark.circle.fill" : "info.circle.fill")
            .font(.footnote)
            .foregroundStyle(isOK ? ClayTheme.mint : ClayTheme.blush)
    }
}
