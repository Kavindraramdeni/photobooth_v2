@preconcurrency import AVFoundation
import SwiftUI
import UIKit

enum CameraSourceType: String, CaseIterable, Identifiable {
    case builtInFront = "iPad Front Camera"
    case builtInBack = "iPad Back Camera"
    case wifiDSLR = "DSLR (Wi-Fi PTP/IP)"
    case localBridge = "DSLR (Local USB Bridge)"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .builtInFront: return "ipad.front.camera"
        case .builtInBack: return "camera.aperture"
        case .wifiDSLR: return "wifi"
        case .localBridge: return "cable.connector"
        }
    }
}

@MainActor
protocol CameraControlling: ObservableObject {
    var isRunning: Bool { get }
    var statusText: String { get }
    func start()
    func stop()
    func capturePhoto() async throws -> UIImage
}

enum CameraError: LocalizedError {
    case permissionDenied
    case captureFailed
    case externalNotConnected(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Camera access was denied. Enable it in iPad Settings > SnapBooth."
        case .captureFailed:
            return "Failed to capture photo from camera."
        case .externalNotConnected(let detail):
            return detail
        }
    }
}

/// Native AVFoundation camera controller for iPad/iPhone built-in cameras.
@MainActor
final class BuiltInCameraService: NSObject, CameraControlling {
    @Published private(set) var isRunning = false
    @Published private(set) var statusText = "Ready"
    @Published var activeSource: CameraSourceType = .builtInFront

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private var continuation: CheckedContinuation<UIImage, Error>?
    private var isConfigured = false

    func start() {
        Task {
            let granted = await requestPermission()
            guard granted else {
                statusText = "Camera Permission Needed"
                return
            }
            configureSessionIfNeeded()
            if !session.isRunning {
                let captureSession = session
                DispatchQueue.global(qos: .userInitiated).async {
                    captureSession.startRunning()
                    DispatchQueue.main.async {
                        self.isRunning = true
                        self.statusText = "Live"
                    }
                }
            }
        }
    }

    func stop() {
        guard session.isRunning else { return }
        let captureSession = session
        DispatchQueue.global(qos: .userInitiated).async {
            captureSession.stopRunning()
            DispatchQueue.main.async {
                self.isRunning = false
                self.statusText = "Paused"
            }
        }
    }

    func switchSource(to source: CameraSourceType) {
        activeSource = source
        guard source == .builtInFront || source == .builtInBack else {
            stop()
            statusText = "External Mode"
            return
        }
        isConfigured = false
        start()
    }

    func capturePhoto() async throws -> UIImage {
        guard activeSource == .builtInFront || activeSource == .builtInBack else {
            throw CameraError.externalNotConnected("Connect your DSLR over Wi-Fi or Local Bridge in Hardware Settings.")
        }
        guard session.isRunning else { throw CameraError.captureFailed }

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let settings = AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .quality
            photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        default:
            return false
        }
    }

    private func configureSessionIfNeeded() {
        guard !isConfigured else { return }
        session.beginConfiguration()
        session.sessionPreset = .photo

        session.inputs.forEach { session.removeInput($0) }

        let position: AVCaptureDevice.Position = (activeSource == .builtInBack) ? .back : .front
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
        }

        if !session.outputs.contains(photoOutput), session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }

        session.commitConfiguration()
        isConfigured = true
    }
}

extension BuiltInCameraService: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        Task { @MainActor in
            if let error {
                continuation?.resume(throwing: error)
                continuation = nil
                return
            }
            guard let data = photo.fileDataRepresentation(),
                  let image = UIImage(data: data) else {
                continuation?.resume(throwing: CameraError.captureFailed)
                continuation = nil
                return
            }
            continuation?.resume(returning: image)
            continuation = nil
        }
    }
}

/// SwiftUI wrapper for AVCaptureVideoPreviewLayer.
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        uiView.previewLayer.session = session
    }

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
