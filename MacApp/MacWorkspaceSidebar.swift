import SwiftUI
import PokeTrainerLabDomain

/// Keep disclosure state separate from destination selection. Expanding a group
/// never navigates, and closing an inspector never collapses the catalogue.
struct MacWorkspaceSidebar: View {
    let model: MacWorkspaceModel
    @Binding var destination: MacWorkspaceModel.Destination?
    @Binding var expandedSidebarGroups: Set<String>

    var body: some View {
        List(selection: Binding(get: { destination }, set: { selection in
            // Hiding a selected row during disclosure must not navigate away.
            if let selection { destination = selection }
        })) {
            Section {
                Label("Home", systemImage: "house").tag(MacWorkspaceModel.Destination.home)
                Label("Collezione", systemImage: "books.vertical").tag(MacWorkspaceModel.Destination.collection)
                Label("Mazzi", systemImage: "square.stack.3d.up").tag(MacWorkspaceModel.Destination.decks)
                Label("Mercato", systemImage: "chart.line.uptrend.xyaxis").tag(MacWorkspaceModel.Destination.market)
            }
            Section("Catalogo") {
                ForEach([CardLanguage.italian, .japanese], id: \.self) { language in
                    let key = "language.\(language.identifier)"
                    MacSidebarDisclosure(
                        title: language == .italian ? "Internazionale" : "Giapponese",
                        icon: language == .italian ? "globe.europe.africa" : "globe.asia.australia",
                        expanded: sidebarExpansion(key), indent: 0, identifier: key
                    )
                    if expandedSidebarGroups.contains(key) {
                        ForEach(model.groups[language] ?? []) { group in
                            let seriesKey = "series.\(language.identifier).\(group.id)"
                            MacSidebarDisclosure(title: group.series.name, expanded: sidebarExpansion(seriesKey),
                                                 indent: 1, identifier: seriesKey)
                            if expandedSidebarGroups.contains(seriesKey) {
                                ForEach(group.sets) { set in
                                    sidebarSet(name: set.name, logos: set.brandingURLCandidates)
                                        .tag(MacWorkspaceModel.Destination.expansion(set))
                                        .accessibilityIdentifier("mac.set.\(set.code)")
                                }
                            }
                        }
                    }
                }
                MacSidebarDisclosure(title: "Pocket", icon: "iphone", expanded: sidebarExpansion("pocket"),
                                     indent: 0, identifier: "pocket")
                if expandedSidebarGroups.contains("pocket") {
                    ForEach(model.pocketSections) { section in
                        let key = "pocket.series.\(section.id)"
                        MacSidebarDisclosure(title: "Serie \(section.series)", expanded: sidebarExpansion(key),
                                             indent: 1, identifier: key)
                        if expandedSidebarGroups.contains(key) {
                            ForEach(section.sets) { set in
                                sidebarSet(name: set.name, logos: set.logoCandidates)
                                    .tag(MacWorkspaceModel.Destination.pocket(set.code))
                                    .accessibilityIdentifier("mac.pocket.set.\(set.code)")
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("mac.sidebar")
        .navigationTitle("Poké TrainerLab")
    }

    private func sidebarExpansion(_ key: String) -> Binding<Bool> {
        Binding(get: { expandedSidebarGroups.contains(key) }, set: { value in
            if value { expandedSidebarGroups.insert(key) } else { expandedSidebarGroups.remove(key) }
        })
    }

    private func sidebarSet(name: String, logos: [URL]) -> some View {
        HStack(spacing: 8) {
            MacRemoteArtwork(candidates: logos, maximumDimension: 120, placeholder: "rectangle.stack")
                .frame(width: 34, height: 23)
            Text(name).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, 25)
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .help(name)
    }
}
