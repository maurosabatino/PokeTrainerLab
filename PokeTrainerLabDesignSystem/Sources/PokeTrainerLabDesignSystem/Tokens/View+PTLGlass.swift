import SwiftUI

public extension View {
    /// Native Liquid Glass surface on iOS 26+, material fallback on the
    /// iOS 17 deployment target. Use for floating bars and overlays only;
    /// content cards keep the Studio pulito surface. Prefer native
    /// NavigationStack, TabView, toolbar, List, Form and searchable over
    /// custom chrome: the system supplies Glass, sizing and spacing.
    @ViewBuilder
    func ptlGlassSurface(cornerRadius: CGFloat = PTLCornerRadius.xl) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius))
        } else {
            background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
        }
    }

    /// Native glass prominent button on iOS 26+, bordered prominent
    /// fallback on iOS 17-25.
    @ViewBuilder
    func ptlProminentButtonStyle() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }
}
