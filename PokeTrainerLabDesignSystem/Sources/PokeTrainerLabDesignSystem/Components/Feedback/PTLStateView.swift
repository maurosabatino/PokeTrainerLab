import SwiftUI

/// Typed content for a full-screen or section state (empty, error,
/// loading, no search results). Callers pass data, not view closures:
/// the optional action is a plain SwiftUI button action with its title.
public struct PTLStateContent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case empty
        case error
        case loading
        case noResults
    }

    public let kind: Kind
    public let title: String
    public let message: String?
    public let systemImage: String
    public let actionTitle: String?

    public init(
        kind: Kind,
        title: String,
        message: String? = nil,
        systemImage: String? = nil,
        actionTitle: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.message = message
        self.systemImage = systemImage ?? Self.defaultSystemImage(for: kind)
        self.actionTitle = actionTitle
    }

    public static func defaultSystemImage(for kind: Kind) -> String {
        switch kind {
        case .empty: "tray"
        case .error: "wifi.exclamationmark"
        case .loading: "hourglass"
        case .noResults: "magnifyingglass"
        }
    }
}

/// One shared Studio pulito state surface for every screen: soft accent
/// icon tile, rounded headline, secondary message and an optional
/// prominent action. Themes change only the palette, never the layout.
public struct PTLStateView: View {
    @Environment(\.appTheme) private var appTheme
    public let content: PTLStateContent
    public let onAction: (() -> Void)?

    public init(_ content: PTLStateContent, onAction: (() -> Void)? = nil) {
        self.content = content
        self.onAction = onAction
    }

    public var body: some View {
        VStack(spacing: PTLSpacing.md) {
            iconTile
            VStack(spacing: PTLSpacing.xs) {
                Text(content.title)
                    .font(PTLTypography.headline)
                    .foregroundStyle(appTheme.palette.textPrimary)
                    .multilineTextAlignment(.center)
                if let message = content.message {
                    Text(message)
                        .font(PTLTypography.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            if content.kind == .loading {
                ProgressView()
                    .tint(appTheme.palette.accent)
                    .accessibilityLabel(content.title)
            }
            if let actionTitle = content.actionTitle, let onAction {
                Button(actionTitle, action: onAction)
                    .buttonStyle(.borderedProminent)
                    .tint(appTheme.palette.accent)
                    .frame(minHeight: 44)
            }
        }
        .padding(PTLSpacing.lg)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var iconTile: some View {
        if content.kind != .loading {
            Image(systemName: content.systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(iconForeground)
                .frame(width: 56, height: 56)
                .background(iconBackground, in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile))
                .accessibilityHidden(true)
        }
    }

    private var iconForeground: Color {
        content.kind == .error ? appTheme.palette.danger : appTheme.palette.accentText
    }

    private var iconBackground: Color {
        content.kind == .error ? appTheme.palette.dangerSoft : appTheme.palette.accentSoft
    }
}

#Preview {
    VStack {
        PTLStateView(PTLStateContent(kind: .empty, title: "Empty", message: "Nothing here yet."))
        PTLStateView(PTLStateContent(kind: .loading, title: "Loading"))
    }
}
