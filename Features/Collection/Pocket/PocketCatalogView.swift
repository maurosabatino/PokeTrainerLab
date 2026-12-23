import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem
import SwiftUI

/// Lightweight route identities; no card arrays or decoded images in the path.
enum ExpansionCatalogRoute: Hashable {
    case physical(CardSet)
    case pocketSet(String)
    case pocketCard(set: String, number: Int)
}

struct PocketCatalogBrowser: View {
    @Environment(\.appTheme) private var appTheme
    let catalog: PocketCatalog
    let search: String
    let sortMode: CollectionSortMode

    private var sets: [PocketSet] {
        let q = search.normalizedForSearch
        let filtered = catalog.sets.filter { set in
            q.isEmpty || [set.code, set.name, set.englishName].contains { $0.normalizedForSearch.contains(q) }
        }
        if sortMode == .name { return filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
        return filtered.sorted { ($0.releaseDate, $0.code) > ($1.releaseDate, $1.code) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            Text("Catalogo digitale · \(catalog.sets.count) set · \(catalog.sets.reduce(0) { $0 + $1.cards.count }) carte")
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.textSecondary)
            LazyVStack(spacing: PTLSpacing.sm) {
                ForEach(sets) { set in
                    NavigationLink(value: ExpansionCatalogRoute.pocketSet(set.code)) {
                        HStack(spacing: PTLSpacing.md) {
                            if let card = set.cards.last {
                                PocketArtwork(card: card, bucket: .rowThumbnail)
                                    .frame(width: 56, height: 78)
                            }
                            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                                Text(set.name).font(.headline).foregroundStyle(appTheme.palette.textPrimary)
                                Text("\(set.code) · \(set.cards.count) carte")
                                    .font(.subheadline).foregroundStyle(appTheme.palette.textSecondary)
                                Text(set.releaseDate).font(.caption).foregroundStyle(appTheme.palette.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        }
                        .padding(PTLSpacing.md)
                        .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: appTheme.cornerRadius))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pocket.set.\(set.code)")
                }
            }
        }
    }
}

struct PocketSetView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var columns = 3
    @State private var query = ""
    let set: PocketSet
    private var cards: [PocketCard] {
        let q = query.normalizedForSearch
        return set.cards.filter { q.isEmpty || $0.name.normalizedForSearch.contains(q) || $0.englishName.normalizedForSearch.contains(q) || $0.numberLabel.contains(q) }
    }
    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: PTLSpacing.sm), count: columns), spacing: PTLSpacing.md) {
                ForEach(cards) { card in
                    NavigationLink(value: ExpansionCatalogRoute.pocketCard(set: set.code, number: card.number)) {
                        VStack(spacing: PTLSpacing.xs) {
                            PocketArtwork(card: card, bucket: .thumbnail)
                                .aspectRatio(5/7, contentMode: .fit)
                            Text("\(card.numberLabel) · \(card.rarityLabel)")
                                .font(.caption2).foregroundStyle(appTheme.palette.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(card.name), \(card.numberLabel)")
                    .accessibilityIdentifier("pocket.card.\(set.code)-\(card.numberLabel)")
                }
            }
            .padding(PTLSpacing.md)
        }
        .background(appTheme.palette.background)
        .navigationTitle(set.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Cerca carte Pocket")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(2...4, id: \.self) { value in
                        Button("\(value) colonne") { columns = value }
                    }
                } label: { Image(systemName: "square.grid.3x3") }
            }
        }
    }
}

struct PocketCardDetailView: View {
    @Environment(\.appTheme) private var appTheme
    let set: PocketSet
    let card: PocketCard
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                PocketArtwork(card: card, bucket: .detail)
                    .aspectRatio(5/7, contentMode: .fit)
                    .frame(maxWidth: 280)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    Text(card.name).font(.title2.weight(.semibold))
                    Text("\(set.code) · \(card.numberLabel) · \(card.rarityLabel)")
                        .font(.subheadline).foregroundStyle(appTheme.palette.textSecondary)
                    Text(card.localizedImage == nil ? "Immagine EN" : "Immagine IT · fallback EN")
                        .font(.caption).foregroundStyle(appTheme.palette.textSecondary)
                }
                if !card.packs.isEmpty {
                    VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                        Text("Buste").font(.headline)
                        ForEach(card.packs, id: \.self) { Text($0) }
                    }
                }
                if let hp = card.health { LabeledContent("PS", value: "\(hp)") }
                if let type = card.element { LabeledContent("Tipo", value: type) }
                if let retreat = card.retreatCost { LabeledContent("Ritirata", value: "\(retreat)") }
                if let weakness = card.weakness { LabeledContent("Debolezza", value: weakness) }
                if card.health == nil && card.cardType == nil {
                    Text("Statistiche non disponibili nella fonte attuale.")
                        .font(.footnote).foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            .padding(PTLSpacing.lg)
        }
        .background(appTheme.palette.background)
        .navigationTitle(card.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PocketArtwork: View {
    @Environment(\.appTheme) private var appTheme
    let card: PocketCard
    let bucket: PTLImageDisplayBucket
    var body: some View {
        CachedAsyncImage(urls: card.imageCandidates, bucket: bucket) { phase in
            if case let .success(image) = phase {
                image.resizable().scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: 8).fill(appTheme.palette.surfaceMuted)
                    .overlay { Text(card.numberLabel).font(.caption) }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 7))
    }
}
