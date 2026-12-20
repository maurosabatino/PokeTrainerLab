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
            context.coordinator.stopRecognition()
        }
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        if controller.isScanning {
            controller.stopScanning()
        }
        coordinator.stopRecognition()
        controller.delegate = nil
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        weak var viewModel: CardScannerViewModel?
        var recognizedItems: [RecognizedItem] = []
        private struct Frame {
            let lines: [String]
            let force: Bool
        }

        private var pendingFrame: Frame?
        private var recognitionTask: Task<Void, Never>?
        private var recognitionRun = UUID()

        init(viewModel: CardScannerViewModel) {
            self.viewModel = viewModel
        }

        func dataScanner(
            _: DataScannerViewController,
            didAdd _: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            recognizedItems = allItems
            forward(items: allItems, force: false)
        }

        func dataScanner(
            _: DataScannerViewController,
            didUpdate _: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            recognizedItems = allItems
            forward(items: allItems, force: false)
        }

        func dataScanner(
            _: DataScannerViewController,
            didRemove _: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            recognizedItems = allItems
            forward(items: allItems, force: false)
        }

        /// Tapping highlighted text is an explicit user action: resolve
        /// everything currently recognized right away.
        func dataScanner(_: DataScannerViewController, didTapOn item: RecognizedItem) {
            forward(items: recognizedItems.isEmpty ? [item] : recognizedItems, force: true)
        }

        func stopRecognition() {
            recognizedItems = []
            pendingFrame = nil
            recognitionRun = UUID()
            recognitionTask?.cancel()
            recognitionTask = nil
        }

        private func forward(items: [RecognizedItem], force: Bool) {
            let lines = items.compactMap { item -> String? in
                guard case let .text(text) = item else { return nil }
                return text.transcript
            }
            guard !lines.isEmpty, force || pendingFrame?.force != true else { return }
            pendingFrame = Frame(lines: lines, force: force)
            guard recognitionTask == nil else { return }
            let run = UUID()
            recognitionRun = run
            recognitionTask = Task { @MainActor [weak self] in
                defer {
                    if self?.recognitionRun == run { self?.recognitionTask = nil }
                }
                while !Task.isCancelled, let frame = self?.pendingFrame, let model = self?.viewModel {
                    self?.pendingFrame = nil
                    await model.handleRecognizedLines(frame.lines, force: frame.force)
                }
            }
        }
    }
}
