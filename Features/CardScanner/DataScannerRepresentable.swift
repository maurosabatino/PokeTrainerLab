import SwiftUI
import VisionKit

/// The only UIKit/VisionKit surface of the scanner feature, isolated in a
/// representable. It forwards recognized text lines to the ViewModel
/// (typed reference, no closure parameters) and starts/stops with
/// `isActive`, so the camera stops while the user confirms a match.
///
/// Device-only: `DataScannerViewController` is unsupported on the
/// simulator. Callers must gate on `CardScannerAvailabilityProviding`
/// and show the manual fallback there; this view is never instantiated
/// when the scanner is unsupported.
struct DataScannerRepresentable: UIViewControllerRepresentable {
    let viewModel: CardScannerViewModel
    let isActive: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.text()],
            qualityLevel: .balanced,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        context.coordinator.viewModel = viewModel
        if isActive, !controller.isScanning {
            do {
                try controller.startScanning()
            } catch {
                Task { @MainActor [weak viewModel] in
                    viewModel?.markScannerUnavailable()
                }
            }
        } else if !isActive, controller.isScanning {
            controller.stopScanning()
        }
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        if controller.isScanning {
            controller.stopScanning()
        }
        controller.delegate = nil
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        weak var viewModel: CardScannerViewModel?

        init(viewModel: CardScannerViewModel) {
            self.viewModel = viewModel
        }

        func dataScanner(
            _: DataScannerViewController,
            didAdd _: [DataScannerViewController.RecognizedItem],
            allItems: [DataScannerViewController.RecognizedItem]
        ) {
            forward(items: allItems, force: false)
        }

        func dataScanner(
            _: DataScannerViewController,
            didUpdate _: [DataScannerViewController.RecognizedItem],
            allItems: [DataScannerViewController.RecognizedItem]
        ) {
            forward(items: allItems, force: false)
        }

        func dataScanner(
            _: DataScannerViewController,
            didRemove _: [DataScannerViewController.RecognizedItem],
            allItems: [DataScannerViewController.RecognizedItem]
        ) {
            forward(items: allItems, force: false)
        }

        /// Tapping highlighted text is an explicit user action: resolve
        /// everything currently recognized right away.
        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn _: DataScannerViewController.RecognizedItem) {
            forward(items: dataScanner.recognizedItems, force: true)
        }

        private func forward(items: [DataScannerViewController.RecognizedItem], force: Bool) {
            let lines = items.compactMap { item -> String? in
                guard case let .text(text) = item else { return nil }
                return text.transcript
            }
            guard !lines.isEmpty else { return }
            Task { @MainActor [weak viewModel] in
                await viewModel?.handleRecognizedLines(lines, force: force)
            }
        }
    }
}
