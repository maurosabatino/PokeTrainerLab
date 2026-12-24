import Observation
import PhotosUI
import PokeTrainerLabDomain
import SwiftUI
import UIKit
import Vision
import PokeTrainerLabDesignSystem

/// Decklist import from a photo, OCR entirely on-device (Vision).
/// Recognized lines are shown editable for confirmation/correction and
/// then handed to the existing import parser/preview: OCR never imports
/// anything by itself. Device-only in practice: the simulator has no
/// camera, and Vision text recognition quality needs real photos.
@Observable
@MainActor
final class DeckPhotoImportModel {
    private(set) var isRecognizing = false
    private(set) var errorMessage: String?
    var editableLines: [String] = []
    private(set) var unrecognizedLines: [String] = []

    private let normalizeUseCase = NormalizeOCRLinesUseCase()
    private let logger: AppLogger?
    /// Monotonic token for the latest recognition request: a slower
    /// earlier photo must never overwrite a newer one's result, error
    /// or `isRecognizing` flag when it finishes last.
    private var recognitionGeneration = 0

    init(logger: AppLogger? = nil) {
        self.logger = logger
    }

    var decklistText: String {
        editableLines
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    func recognize(image: UIImage) async {
        recognitionGeneration += 1
        let generation = recognitionGeneration
        isRecognizing = true
        errorMessage = nil
        // Clear the previous photo's lines up front: if this one fails,
        // stale lines must not read as its result.
        editableLines = []
        unrecognizedLines = []
        defer {
            if generation == recognitionGeneration {
                isRecognizing = false
            }
        }
        guard let cgImage = Self.preparedCGImage(from: image) else {
            errorMessage = L10n.DeckPhotoImport.failed
            return
        }
        do {
            let lines = try await Self.recognizeText(in: cgImage)
            guard generation == recognitionGeneration else { return }
            let output = normalizeUseCase.execute(recognizedLines: lines)
            editableLines = output.candidateLines
            unrecognizedLines = output.unrecognizedLines
            if editableLines.isEmpty {
                errorMessage = L10n.DeckPhotoImport.noText
            }
        } catch {
            guard generation == recognitionGeneration else { return }
            logger?.error("Deck photo OCR failed: \(error)")
            errorMessage = L10n.DeckPhotoImport.failed
        }
    }

    /// Photo loading itself failed (picker/camera): surface it instead
    /// of silently keeping whatever was on screen, and invalidate any
    /// recognition still in flight for the previous photo.
    func reportImageLoadFailure() {
        recognitionGeneration += 1
        isRecognizing = false
        editableLines = []
        unrecognizedLines = []
        errorMessage = L10n.DeckPhotoImport.failed
    }

    /// Downsamples to a Vision-friendly size and bakes the image
    /// orientation into the pixels. `image.cgImage` alone ignores
    /// `imageOrientation`, so a portrait camera photo reached Vision
    /// rotated; drawing through a renderer applies it. The long side
    /// cap bounds Vision's memory/time on full-resolution photos
    /// while staying well above decklist-text legibility.
    private static func preparedCGImage(from image: UIImage) -> CGImage? {
        let maxDimension: CGFloat = 2_400
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let prepared = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return prepared.cgImage
    }

    /// VNRecognizeTextRequest off the main actor; accurate level because
    /// a decklist photo is a one-shot user action, not a live feed.
    private nonisolated static func recognizeText(in cgImage: CGImage) async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            // Vision can report an error in the completion handler and
            // also throw from `perform`; resume exactly once.
            let resumeOnce = ResumeOnce(continuation: continuation)
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    resumeOnce.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                // Reading order: top-to-bottom, then left-to-right.
                let sorted = observations.sorted { lhs, rhs in
                    if abs(lhs.boundingBox.midY - rhs.boundingBox.midY) > 0.01 {
                        return lhs.boundingBox.midY > rhs.boundingBox.midY
                    }
                    return lhs.boundingBox.minX < rhs.boundingBox.minX
                }
                // Cap before materialising strings: only the first
                // lines in reading order can become decklist rows.
                let lines = sorted
                    .prefix(NormalizeOCRLinesUseCase.maxLines)
                    .compactMap { $0.topCandidates(1).first?.string }
                resumeOnce.resume(returning: lines)
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                resumeOnce.resume(throwing: error)
            }
        }
    }
}

/// Exactly-once continuation resume for the Vision request above.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<[String], Error>?

    init(continuation: CheckedContinuation<[String], Error>) {
        self.continuation = continuation
    }

    func resume(returning lines: [String]) {
        take()?.resume(returning: lines)
    }

    func resume(throwing error: Error) {
        take()?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<[String], Error>? {
        lock.lock()
        defer { lock.unlock() }
        let taken = continuation
        continuation = nil
        return taken
    }
}

struct DeckPhotoImportView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    @State private var model: DeckPhotoImportModel
    @State private var photoItem: PhotosPickerItem?
    @State private var isCameraPresented = false

    let onUseText: (String) -> Void

    init(logger: AppLogger? = nil, onUseText: @escaping (String) -> Void) {
        _model = State(initialValue: DeckPhotoImportModel(logger: logger))
        self.onUseText = onUseText
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(L10n.DeckPhotoImport.choose, systemImage: "photo")
                    }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            isCameraPresented = true
                        } label: {
                            Label(L10n.DeckPhotoImport.camera, systemImage: "camera")
                        }
                    } else {
                        Label(L10n.DeckPhotoImport.cameraUnavailable, systemImage: "camera.slash")
                            .font(.footnote)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    if model.isRecognizing {
                        HStack(spacing: PTLSpacing.sm) {
                            ProgressView()
                            Text(L10n.DeckPhotoImport.recognizing)
                        }
                    }
                } footer: {
                    Text(L10n.DeckPhotoImport.hint)
                }
                if let errorMessage = model.errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(appTheme.palette.warning)
                    }
                }
                if !model.editableLines.isEmpty {
                    Section(L10n.DeckPhotoImport.lines) {
                        ForEach(model.editableLines.indices, id: \.self) { index in
                            TextField(
                                L10n.DeckPhotoImport.lines,
                                text: Bindable(model).editableLines[index]
                            )
                            .font(.system(.footnote, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        }
                        .onDelete { model.editableLines.remove(atOffsets: $0) }
                        Button(L10n.DeckPhotoImport.use) {
                            onUseText(model.decklistText)
                            dismiss()
                        }
                    }
                }
                if !model.unrecognizedLines.isEmpty {
                    Section(L10n.DeckPhotoImport.unrecognized) {
                        ForEach(model.unrecognizedLines, id: \.self) { line in
                            Text(line)
                                .font(.footnote)
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                    }
                }
            }
            .navigationTitle(L10n.DeckPhotoImport.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
            }
            .sheet(isPresented: $isCameraPresented) {
                CameraPickerRepresentable(model: model)
                    .ignoresSafeArea()
            }
            .task(id: photoItem) {
                guard let photoItem else { return }
                do {
                    guard let data = try await photoItem.loadTransferable(type: Data.self),
                          let image = UIImage(data: data) else {
                        model.reportImageLoadFailure()
                        return
                    }
                    await model.recognize(image: image)
                } catch {
                    // A cancelled task (newer photo picked) is not a
                    // load failure for the photo now on screen.
                    guard !Task.isCancelled else { return }
                    model.reportImageLoadFailure()
                }
            }
        }
    }
}

/// Minimal camera capture; the image goes straight to on-device OCR and
/// is never stored or uploaded.
private struct CameraPickerRepresentable: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let model: DeckPhotoImportModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        context.coordinator.onFinish = { dismiss() }
        return picker
    }

    func updateUIViewController(_: UIImagePickerController, context: Context) {
        context.coordinator.model = model
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        weak var model: DeckPhotoImportModel?
        var onFinish: (() -> Void)?

        init(model: DeckPhotoImportModel) {
            self.model = model
        }

        func imagePickerController(
            _: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = info[.originalImage] as? UIImage
            onFinish?()
            guard let image else {
                Task { @MainActor [weak model] in model?.reportImageLoadFailure() }
                return
            }
            Task { @MainActor [weak model] in await model?.recognize(image: image) }
        }

        func imagePickerControllerDidCancel(_: UIImagePickerController) {
            onFinish?()
        }
    }
}
