import AVFoundation
import Foundation
import VisionKit

/// Whether the VisionKit data scanner can run right now. The scanner is
/// device-only: on the simulator (and on hardware without the Neural
/// Engine support VisionKit requires) `isSupported` is false and the UI
/// falls back to manual search instead of showing a dead camera view.
enum CardScannerAvailability: Equatable, Sendable {
    case available
    case unsupported
    case permissionNotDetermined
    case permissionDenied
}

/// Typed seam over the system checks so the ViewModel can be tested
/// without a camera. The live implementation is the only place that reads
/// `DataScannerViewController` support and camera authorization.
protocol CardScannerAvailabilityProviding: Sendable {
    @MainActor func availability() -> CardScannerAvailability
    func requestPermission() async -> Bool
}

struct LiveCardScannerAvailabilityProvider: CardScannerAvailabilityProviding {
    @MainActor func availability() -> CardScannerAvailability {
        guard DataScannerViewController.isSupported else {
            return .unsupported
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return DataScannerViewController.isAvailable ? .available : .unsupported
        case .notDetermined:
            return .permissionNotDetermined
        case .denied, .restricted:
            return .permissionDenied
        @unknown default:
            return .unsupported
        }
    }

    func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }
}
