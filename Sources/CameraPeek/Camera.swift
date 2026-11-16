import AVFoundation

/// The capture session behind the preview. Running only while the window is open, so the camera light is off otherwise.
final class Camera {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.morrishoresh.CameraPeek.camera")
    private var input: AVCaptureDeviceInput?

    /// Cameras that can be shown: built-in, external, and Continuity Camera (iPhone).
    static var devices: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                         mediaType: .video, position: .unspecified).devices
    }

    /// The camera with this unique ID, or the default one.
    static func device(id: String?) -> AVCaptureDevice? {
        devices.first { $0.uniqueID == id } ?? AVCaptureDevice.default(for: .video) ?? devices.first
    }

    var device: AVCaptureDevice? { input?.device }

    /// Switches the session to `device`; `completion` runs on the main queue once the session uses it.
    func use(_ device: AVCaptureDevice, completion: @escaping () -> Void = {}) {
        queue.async { [self] in
            session.beginConfiguration()
            if let input { session.removeInput(input) }
            input = nil
            if let newInput = try? AVCaptureDeviceInput(device: device), session.canAddInput(newInput) {
                session.addInput(newInput)
                input = newInput
            }
            session.commitConfiguration()
            DispatchQueue.main.async(execute: completion)
        }
    }

    func start() {
        queue.async { [self] in
            if !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }
}
