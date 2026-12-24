import SwiftUI

public extension View {
    /// Native Liquid Glass surface. Latest-iOS-only app: no availability
    /// fallback. Use for floating bars and overlays; content cards keep
    /// the Studio pulito surface. Prefer native NavigationStack, TabView,
    /// toolbar, List, Form and searchable over custom chrome: the system
    /// supplies Glass, sizing and spacing.
    func ptlGlassSurface(cornerRadius: CGFloat = PTLCornerRadius.xl) -> some View {
        glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius))
    }

    /// Native glass prominent button, latest iOS only.
    func ptlProminentButtonStyle() -> some View {
        buttonStyle(.glassProminent)
    }
}
