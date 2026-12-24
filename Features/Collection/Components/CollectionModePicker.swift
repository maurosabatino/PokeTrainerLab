import SwiftUI

struct CollectionModePicker: View {
    @Binding var selectedMode: CollectionDisplayMode

    var body: some View {
        Picker(L10n.Common.view, selection: $selectedMode) {
            ForEach(CollectionDisplayMode.allCases, id: \.self) { mode in
                Text(mode.title)
                    .tag(mode)
            }
        }
        .pickerStyle(.segmented)
    }
}

#Preview {
    @Previewable @State var selectedMode: CollectionDisplayMode = .regular

    CollectionModePicker(selectedMode: $selectedMode)
        .padding()
}
