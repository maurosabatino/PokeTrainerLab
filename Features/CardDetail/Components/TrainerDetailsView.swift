import SwiftUI
import PokeTrainerLabDomain

struct TrainerDetailsView: View {
    let details: TrainerDetails

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.CardDetail.trainerDetailsTitle)
                .font(.headline)

            row(title: L10n.CardDetail.subtype, value: details.subtype.localizedName)

            if let rawSubtype = details.rawSubtype {
                row(title: L10n.CardDetail.subtype, value: rawSubtype)
            }
        }
        .padding()
        .background(.gray.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func row(
        title: String,
        value: String
    ) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
                .fontWeight(.semibold)
        }
        .font(.subheadline)
    }
}

private extension TrainerSubtype {
    var localizedName: String {
        switch self {
        case .item:
            String(localized: "trainer_subtype_item")
        case .supporter:
            String(localized: "trainer_subtype_supporter")
        case .stadium:
            String(localized: "trainer_subtype_stadium")
        case .tool:
            String(localized: "trainer_subtype_tool")
        case .technicalMachine:
            String(localized: "trainer_subtype_technical_machine")
        case .unknown:
            String(localized: "trainer_subtype_unknown")
        }
    }
}
