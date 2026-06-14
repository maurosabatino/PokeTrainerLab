import SwiftUI

struct SetsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Set",
                systemImage: "square.grid.2x2",
                description: Text(verbatim: "Qui visualizzeremo i set disponibili e il completamento.")
            )
            .navigationTitle("Set")
        }
    }
}

#Preview {
    SetsView()
}
