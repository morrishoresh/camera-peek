import AppKit
import AVFoundation

/// Floating window showing the camera, or a note when camera access is off. A non-activating panel, so it becomes
/// key when opened from the status item even though macOS does not activate the app for that click.
final class CameraWindow: NSPanel {
    private static let defaultSize = NSSize(width: 480, height: 270)
    private static let minWidth: CGFloat = 200

    private let previewView = NSView()
    private let previewLayer: AVCaptureVideoPreviewLayer
    private let deniedView = NSStackView()

    init(session: AVCaptureSession) {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        super.init(contentRect: NSRect(origin: .zero, size: Self.defaultSize),
                   styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "CameraPeek"
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        backgroundColor = .black
        minSize = NSSize(width: Self.minWidth, height: Self.minWidth * 9 / 16)

        previewLayer.videoGravity = .resizeAspectFill
        previewView.wantsLayer = true
        previewView.layer = previewLayer
        contentView = previewView

        let message = NSTextField(wrappingLabelWithString: "Camera access is off for CameraPeek.")
        message.alignment = .center
        message.textColor = .white
        let button = NSButton(title: "Open Camera Settings…", target: self, action: #selector(openCameraSettings))
        deniedView.orientation = .vertical
        deniedView.spacing = 12
        deniedView.addArrangedSubview(message)
        deniedView.addArrangedSubview(button)
        deniedView.isHidden = true
        deniedView.translatesAutoresizingMaskIntoConstraints = false
        previewView.addSubview(deniedView)
        NSLayoutConstraint.activate([
            deniedView.centerXAnchor.constraint(equalTo: previewView.centerXAnchor),
            deniedView.centerYAnchor.constraint(equalTo: previewView.centerYAnchor),
            deniedView.widthAnchor.constraint(lessThanOrEqualTo: previewView.widthAnchor, constant: -32),
        ])
    }

    /// Esc closes the window.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53 {
            close()
            return
        }
        super.sendEvent(event)
    }

    override var canBecomeKey: Bool { true }

    var isMirrored = true {
        didSet { applyMirroring() }
    }

    var showsAccessDenied = false {
        didSet { deniedView.isHidden = !showsAccessDenied }
    }

    /// Call once the session has its input, so the preview's connection exists.
    func applyMirroring() {
        guard let connection = previewLayer.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = isMirrored
    }

    /// Keeps the window at the camera's aspect ratio.
    func fit(to device: AVCaptureDevice) {
        let dimensions = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        guard dimensions.width > 0, dimensions.height > 0 else { return }
        let aspect = NSSize(width: CGFloat(dimensions.width), height: CGFloat(dimensions.height))
        contentAspectRatio = aspect
        var frame = self.frame
        let height = frame.width * aspect.height / aspect.width
        frame.origin.y += frame.height - height
        frame.size.height = height
        setFrame(frame, display: true)
    }

    @objc private func openCameraSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
    }
}
