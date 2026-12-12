import AVFoundation
import SwiftUI
import Vision
import VisionKit

/// Whether the add-a-copy flow can scan, and what it says instead when it can't.
/// Typing the barcode and searching work in every case.
enum BarcodeScanAccess: Equatable {
    /// The camera is ready: show the scan button
    case ready
    /// The camera hasn't been asked for yet: show the scan button and ask on the tap
    case askFirst
    /// The camera was refused: type the barcode instead, or turn it on in Settings
    case denied
    /// This device can't scan
    case unavailable

    static func of(supported: Bool, available: Bool, camera: AVAuthorizationStatus) -> BarcodeScanAccess {
        guard supported else { return .unavailable }
        switch camera {
        case .notDetermined: return .askFirst
        case .denied, .restricted: return .denied
        // Granted, but the scanner can still be off, as under Screen Time restrictions
        case .authorized: return available ? .ready : .unavailable
        @unknown default: return .unavailable
        }
    }

    /// The device as it is now
    static var current: BarcodeScanAccess {
        of(
            supported: DataScannerViewController.isSupported,
            available: DataScannerViewController.isAvailable,
            camera: AVCaptureDevice.authorizationStatus(for: .video)
        )
    }

    var canScan: Bool { self == .ready || self == .askFirst }

    /// What shows in place of the scan button
    var message: String? {
        switch self {
        case .ready, .askFirst: return nil
        case .denied: return "Camera access is off, so type the barcode instead. You can turn it on in Settings."
        case .unavailable: return "This device can’t scan barcodes, so type it instead."
        }
    }
}

enum Barcode {
    /// The forms a scanned or typed barcode may be saved in, the one to save
    /// first. The scanner reads a 12-digit UPC-A as a 13-digit EAN with a
    /// leading zero, and people type what's printed, so both are tried. Digits,
    /// spaces and dashes come down to the digits, as the server stores them.
    static func candidates(_ raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == " " || $0 == "-") }) else { return [trimmed] }
        let digits = trimmed.filter { $0.isASCII && $0.isNumber }
        if digits.count == 13, digits.hasPrefix("0") { return [String(digits.dropFirst()), digits] }
        if digits.count == 12 { return [digits, "0" + digits] }
        return digits.isEmpty ? [] : [digits]
    }
}

/// The camera, reading EAN and UPC barcodes. It calls onScan once, with the first one it reads.
struct BarcodeScannerView: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning, !context.coordinator.done {
            try? scanner.startScanning()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onScan: (String) -> Void
        private(set) var done = false

        init(onScan: @escaping (String) -> Void) {
            self.onScan = onScan
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for item in addedItems {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue, !payload.isEmpty {
                    done = true
                    dataScanner.stopScanning()
                    Haptics.success()
                    onScan(payload)
                    return
                }
            }
        }
    }
}

/// The scanner full screen, with a way out
struct BarcodeScannerScreen: View {
    @Environment(\.dismiss) private var dismiss
    let onScan: (String) -> Void

    var body: some View {
        NavigationStack {
            BarcodeScannerView { code in
                onScan(code)
                dismiss()
            }
            .ignoresSafeArea()
            .navigationTitle("Scan a barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
