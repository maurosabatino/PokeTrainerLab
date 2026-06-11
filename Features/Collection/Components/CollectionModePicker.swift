import SwiftUI

struct CollectionModePicker: View {
    @Binding var selectedMode: CollectionDisplayMode

    var body: some View {
        Picker("Vista", selection: $selectedMode) {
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
