import SwiftUI

/// Shared list / mosaic presentation for every collection-like screen.
/// The choice is remembered per screen through `PTLStoredLayout`.
public enum PTLCollectionLayout: String, CaseIterable, Sendable {
    case list
    case grid

    public var symbolName: String {
        switch self {
        case .list: "list.bullet"
        case .grid: "square.grid.2x2"
        }
    }

    public var toggled: PTLCollectionLayout {
        self == .list ? .grid : .list
    }

    /// Mosaic density chosen by the user: three artwork-first columns.
    /// Spacing, margins, aspect ratio and the info overlay all come
    /// from `PTLCardGridLayout`, the centralized grid tokens.
    public static var gridColumns: [GridItem] {
        PTLCardGridLayout.columns
    }

    public static func storageKey(screenID: String) -> String {
        "ptl.layout.\(screenID)"
    }
}

/// `@AppStorage`-backed layout choice, one key per screen so each list
/// remembers its own presentation independently.
@propertyWrapper
public struct PTLStoredLayout: DynamicProperty {
    @AppStorage private var rawValue: String

    public init(_ screenID: String, default defaultLayout: PTLCollectionLayout = .list) {
        _rawValue = AppStorage(wrappedValue: defaultLayout.rawValue, PTLCollectionLayout.storageKey(screenID: screenID))
    }

    public var wrappedValue: PTLCollectionLayout {
        get { PTLCollectionLayout(rawValue: rawValue) ?? .list }
        nonmutating set { rawValue = newValue.rawValue }
    }

    public var projectedValue: Binding<PTLCollectionLayout> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
    }
}

/// Native toolbar toggle between list and mosaic. Labels are injected by
/// the app so the DesignSystem stays free of localization resources.
public struct PTLLayoutToggle: View {
    @Binding private var layout: PTLCollectionLayout
    private let listLabel: String
    private let gridLabel: String

    public init(layout: Binding<PTLCollectionLayout>, listLabel: String, gridLabel: String) {
        _layout = layout
        self.listLabel = listLabel
        self.gridLabel = gridLabel
    }

    public var body: some View {
        Menu {
            PTLLayoutPicker(
                layout: $layout,
                viewLabel: layout == .list ? listLabel : gridLabel,
                listLabel: listLabel,
                gridLabel: gridLabel
            )
        } label: {
            Image(systemName: layout.symbolName)
        }
        .accessibilityLabel(layout == .list ? listLabel : gridLabel)
    }
}

/// Layout choice as menu content, for screens whose toolbar already
/// carries search + avatar + overflow: the picker lives inside the
/// overflow `Menu` as a native submenu with checkmarks, instead of
/// taking a toolbar slot of its own. Labels are injected by the app so
/// the DesignSystem stays free of localization resources.
public struct PTLLayoutPicker: View {
    @Binding private var layout: PTLCollectionLayout
    private let viewLabel: String
    private let listLabel: String
    private let gridLabel: String

    public init(
        layout: Binding<PTLCollectionLayout>,
        viewLabel: String,
        listLabel: String,
        gridLabel: String
    ) {
        _layout = layout
        self.viewLabel = viewLabel
        self.listLabel = listLabel
        self.gridLabel = gridLabel
    }

    public var body: some View {
        Picker(selection: $layout) {
            Label(listLabel, systemImage: PTLCollectionLayout.list.symbolName)
                .tag(PTLCollectionLayout.list)
            Label(gridLabel, systemImage: PTLCollectionLayout.grid.symbolName)
                .tag(PTLCollectionLayout.grid)
        } label: {
            Label(viewLabel, systemImage: layout.symbolName)
        }
    }
}
