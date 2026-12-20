import Observation
import PokeTrainerLabDomain
import SwiftUI
import VisionKit
import PokeTrainerLabDesignSystem

/// Import side of deck sharing: scan a QR (device-only VisionKit) or
/// paste the code, preview the deck, and only then hand it to the normal
/// import flow for catalog resolution and confirmation.
@Observable
@MainActor
final class DeckShareImportModel {
    var pastedCode = ""
    private(set) var preview: DeckSharePayload?
    private(set) var errorMessage: String?
    private(set) var isScanning = false

    private let codec = DeckShareCodecUseCase()
    private let availabilityProvider: CardScannerAvailabilityProviding

    init(availabilityProvider: CardScannerAvailabilityProviding = LiveCardScannerAvailabilityProvider()) {
        self.availabilityProvider = availabilityProvider
    }

    var scannerAvailability: CardScannerAvailability {
        availabilityProvider.availability()
    }

    func startScanning() async {
        switch scannerAvailability {
        case .available:
            isScanning = true
        case .permissionNotDetermined:
            isScanning = await availabilityProvider.requestPermission()
            if !isScanning { errorMessage = L10n.DeckShare.scannerUnavailable }
        case .unsupported, .permissionDenied:
            errorMessage = L10n.DeckShare.scannerUnavailable
        }
    }

    func stopScanning() {
        isScanning = false
    }

    func handleScannedCode(_ code: String) {
        pastedCode = code
        isScanning = false
        decode()
    }

    func decode() {
        errorMessage = nil
        preview = nil
        do {
            preview = try codec.decode(pastedCode)
        } catch DeckShareCodecError.unsupportedVersion(let version) {
            errorMessage = L10n.DeckShare.unsupportedVersion(version)
        } catch {
            errorMessage = L10n.DeckShare.invalid
        }
    }
}

struct DeckShareImportView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    @State private var model = DeckShareImportModel()

    let onUsePayload: (DeckSharePayload) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        Task { await model.startScanning() }
                    } label: {
                        Label(L10n.DeckShare.scan, systemImage: "qrcode.viewfinder")
                    }
                    if model.isScanning {
                        QRScannerRepresentable(model: model)
                            .frame(height: 280)
                    }
                }
                Section {
                    TextEditor(text: Bindable(model).pastedCode)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(minHeight: 90)
                        .accessibilityLabel(L10n.DeckShare.pastePlaceholder)
                    Button(L10n.DeckShare.preview) { model.decode() }
                        .disabled(model.pastedCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text(L10n.DeckShare.pastePlaceholder)
                }
                if let errorMessage = model.errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(appTheme.palette.warning)
                    }
                }
                if let preview = model.preview {
                    Section(L10n.DeckShare.preview) {
                        LabeledContent(preview.deckName, value: L10n.DeckShare.cardsCount(preview.totalCards))
                        ForEach(Array(preview.lines.enumerated()), id: \.offset) { _, line in
                            Text(verbatim: "\(line.quantity)× \(line.name) \(line.setCode) \(line.collectorNumber)")
                                .font(.subheadline)
                        }
                        Button(L10n.DeckShare.usePreview) {
                            onUsePayload(preview)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(L10n.DeckShare.importTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
            }
            .onDisappear { model.stopScanning() }
        }
    }
}

/// VisionKit QR scanner, device-only: callers gate on availability and
/// the paste field above is the fallback everywhere else.
private struct QRScannerRepresentable: UIViewControllerRepresentable {
    let model: DeckShareImportModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        context.coordinator.model = model
        if !controller.isScanning {
            do {
                try controller.startScanning()
            } catch {
                Task { @MainActor [weak model] in model?.stopScanning() }
            }
        }
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        if controller.isScanning { controller.stopScanning() }
        controller.delegate = nil
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        weak var model: DeckShareImportModel?

        init(model: DeckShareImportModel) {
            self.model = model
        }

        func dataScanner(
            _: DataScannerViewController,
            didAdd addedItems: [RecognizedItem],
            allItems _: [RecognizedItem]
        ) {
            for item in addedItems {
                guard case let .barcode(barcode) = item,
                      let payload = barcode.payloadStringValue else { continue }
                Task { @MainActor [weak model] in model?.handleScannedCode(payload) }
                return
            }
        }
    }
}
