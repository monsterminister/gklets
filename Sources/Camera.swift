// Camera – shows the picture of a connected camera in a Gklet ("type": "camera").
//   interval 0  → live video (the camera stays on)
//   interval >0 → a snapshot every n seconds (the camera is on only briefly)

import AppKit
import AVFoundation
import CoreImage

enum CameraError {
    case denied, notFound(String?)

    var message: String {
        switch self {
        case .denied:
            return L("Camera access is not allowed – System Settings → Privacy & Security → Camera")
        case .notFound(let name):
            return name.map { String(format: L("Camera “%@” not found"), $0) } ?? L("No camera found")
        }
    }
}

final class CameraFeed: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "gklets.camera")
    private let output = AVCaptureVideoDataOutput()
    private var framesSeen = 0
    private var pending: ((CGImage?) -> Void)?
    private let mirror: Bool

    /// Names of all cameras macOS can see (built-in, USB, Continuity Camera).
    static var deviceNames: [String] { devices.map(\.localizedName) }

    private static var devices: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                         mediaType: .video, position: .unspecified).devices
    }

    /// Finds the camera whose name contains `name` (any camera if nil/empty).
    static func device(named name: String?) -> AVCaptureDevice? {
        if let name, !name.isEmpty {
            return devices.first { $0.localizedName.localizedCaseInsensitiveContains(name) }
        }
        return AVCaptureDevice.default(for: .video) ?? devices.first
    }

    /// Asks for camera permission if needed; calls back on the main thread.
    static func withPermission(_ done: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: done(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async { done(ok) } }
        default: done(false)
        }
    }

    init?(device: AVCaptureDevice, mirror: Bool) {
        self.mirror = mirror
        super.init()
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return nil }
        session.beginConfiguration()
        session.sessionPreset = .high
        session.addInput(input)
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
    }

    // MARK: Live

    func startLive() { queue.async { [session] in if !session.isRunning { session.startRunning() } } }
    func stop() { queue.async { [session] in if session.isRunning { session.stopRunning() } } }

    func makePreviewLayer() -> AVCaptureVideoPreviewLayer {
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        if let conn = layer.connection, conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = mirror
        }
        return layer
    }

    // MARK: Snapshot

    /// Turns the camera on, waits a moment for exposure, delivers one frame and turns it off again.
    func snapshot(_ done: @escaping (CGImage?) -> Void) {
        queue.async { [self] in
            framesSeen = 0
            pending = done
            output.setSampleBufferDelegate(self, queue: queue)
            if !session.isRunning { session.startRunning() }
            queue.asyncAfter(deadline: .now() + 6) { [weak self] in   // give up if no frame arrives
                guard let self, let p = self.pending else { return }
                self.pending = nil
                self.session.stopRunning()
                DispatchQueue.main.async { p(nil) }
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        framesSeen += 1
        guard framesSeen >= 15, let done = pending, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        pending = nil
        var image = CIImage(cvPixelBuffer: buffer)
        if mirror { image = image.oriented(.upMirrored) }
        let cg = CIContext().createCGImage(image, from: image.extent)
        session.stopRunning()
        DispatchQueue.main.async { done(cg) }
    }
}

/// Hosts the live preview layer and keeps it sized to the view.
final class CameraLiveView: NSView {
    var previewLayer: AVCaptureVideoPreviewLayer? {
        didSet {
            oldValue?.removeFromSuperlayer()
            if let previewLayer { layer?.addSublayer(previewLayer); needsLayout = true }
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer?.frame = bounds
        CATransaction.commit()
    }
}
