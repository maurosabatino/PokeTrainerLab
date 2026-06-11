import SwiftUI

struct HomeView: View {
    @StateObject private var viewModel: HomeViewModel

    init(cardRepository: CardRepository) {
        _viewModel = StateObject(
            wrappedValue: HomeViewModel(cardRepository: cardRepository)
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Poké TrainerLab")
                        .font(.largeTitle)
                        .fontWeight(.bold)

                    Text("Organizza le tue carte. Costruisci il tuo prossimo mazzo.")
                        .font(.body)
                        .foregroundStyle(.secondary)

                    Divider()

                    Text("Record caricati da Malie")
                        .font(.headline)

                    Text("\(viewModel.cardsCount)")
                        .font(.system(size: 48, weight: .bold, design: .rounded))

                    if let sampleCardName = viewModel.sampleCardName {
                        Text("Prima carta: \(sampleCardName)")
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        metricRow(title: "Varianti / printing", value: viewModel.variantCardsCount)
                        metricRow(title: "Carte funzionali", value: viewModel.functionalCardsCount)
                        metricRow(title: "Gruppi limite mazzo", value: viewModel.deckLimitGroupsCount)
                        metricRow(title: "Nomi localizzati", value: viewModel.localizedNameGroupsCount)
                        metricRow(title: "Pokémon", value: viewModel.pokemonCount)
                        metricRow(title: "Trainer", value: viewModel.trainerCount)
                        metricRow(title: "Con abilità", value: viewModel.cardsWithAbilitiesCount)
                        metricRow(title: "Danno alto", value: viewModel.highDamageCardsCount)
                        metricRow(title: "ACE SPEC", value: viewModel.aceSpecCount)
                        metricRow(title: "Pokémon-ex", value: viewModel.pokemonExCount)
                        metricRow(title: "Mega Pokémon-ex", value: viewModel.megaPokemonExCount)
                        metricRow(title: "Basic Energy", value: viewModel.basicEnergyCount)
                        metricRow(title: "Special Energy", value: viewModel.specialEnergyCount)
                        metricRow(title: "Energy unknown", value: viewModel.unknownEnergyCount)
                    }
                    .padding()
                    .background(.gray.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                .padding()
            }
            .navigationTitle("Home")
            .task {
                await viewModel.load()
            }
        }
    }

    private func metricRow(
        title: String,
        value: Int
    ) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)

            Spacer()

            Text("\(value)")
                .fontWeight(.bold)
        }
    }
}

#Preview {
    HomeView(cardRepository: MockCardRepository())
}
