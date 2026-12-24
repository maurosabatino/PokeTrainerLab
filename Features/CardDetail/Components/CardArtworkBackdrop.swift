import SwiftUI
import PokeTrainerLabDesignSystem

/// Resolve the same image candidates as the card, with a small decode.
/// The result is cached in view state per artwork, independent of tilt.
struct CardArtworkBackdrop: View {
    enum Presentation { case fullscreen, detail }

    private struct Sample {
        let candidates: [URL]
        let palette: PTLArtworkPalette
    }

    let candidates: [URL]
    let presentation: Presentation
    @Environment(\.ptlImagePipeline) private var pipeline
    @Environment(\.appTheme) private var appTheme
    @Environment(\.colorScheme) private var colorScheme
    @State private var sample: Sample?

    init(candidates: [URL], presentation: Presentation = .fullscreen) {
        self.candidates = candidates
        self.presentation = presentation
    }

    // Never show a previous card's hues while a new sample is in flight.
    private var palette: PTLArtworkPalette? {
        sample?.candidates == candidates ? sample?.palette : nil
    }

    var body: some View {
        Group {
            switch presentation {
            case .fullscreen: fullscreenBackdrop.ignoresSafeArea()
            case .detail: detailBackdrop
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .task(id: candidates) {
            guard !candidates.isEmpty else { return }
            do {
                let image = try await pipeline.image(for: PTLImageRequest(candidates: candidates, bucket: .rowThumbnail))
                guard let cgImage = image.cgImage, !Task.isCancelled else { return }
                let result = await Task.detached(priority: .utility) { PTLArtworkPalette.sample(cgImage) }.value
                guard !Task.isCancelled, let result else { return }
                sample = Sample(candidates: candidates, palette: result)
            } catch { /* Missing artwork keeps the neutral background. */ }
        }
    }

    private var fullscreenBackdrop: some View {
        ZStack {
            PTLColors.fullscreenBackground
            if let palette {
                LinearGradient(colors: [color(palette.top), color(palette.bottom), .black],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [color(palette.bottom).opacity(0.6), .clear],
                               center: .center, startRadius: 16, endRadius: 360)
            } else {
                RadialGradient(colors: [PTLColors.overlayText.opacity(0.12), .clear],
                               center: .center, startRadius: 8, endRadius: 410)
            }
        }
    }

    private var detailBackdrop: some View {
        let background = appTheme.palette.background
        return ZStack {
            background
            if let palette {
                LinearGradient(colors: [detailColor(palette.top).opacity(0.55), detailColor(palette.bottom).opacity(0.40)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            } else {
                RadialGradient(colors: [appTheme.palette.accentSoft, background],
                               center: .center, startRadius: 12, endRadius: 210)
            }
            // Fade into the active theme above the identity/pager. The color
            // is confined to the artwork stage; no tint under text or controls.
            LinearGradient(stops: [
                .init(color: background, location: 0),
                .init(color: .clear, location: 0.20),
                .init(color: .clear, location: 0.58),
                .init(color: background, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
    }

    /// The fullscreen sampler deliberately returns dark hues. Lift their
    /// luminance for the light detail surface while retaining hue and chroma.
    private func detailColor(_ rgb: PTLArtworkPalette.RGB) -> Color {
        let peak = max(rgb.red, rgb.green, rgb.blue, 0.001)
        let brightness = colorScheme == .dark ? 0.52 : 0.88
        func channel(_ value: Double) -> Double {
            brightness * pow(value / peak, 1.35)
        }
        return Color(red: channel(rgb.red), green: channel(rgb.green), blue: channel(rgb.blue))
    }

    private func color(_ rgb: PTLArtworkPalette.RGB) -> Color {
        Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
