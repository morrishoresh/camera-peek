import AppKit
import AVFoundation

/// Floating window showing the camera, or a note when camera access is off. A non-activating panel, so it becomes
/// key when opened from the status item even though macOS does not activate the app for that click.
/// While the camera starts, a lens stands in for the picture, which fades in over it. Moving the pointer over the
/// window shows a control bar for choosing the camera and mirroring.
final class CameraWindow: NSPanel {
    struct CameraChoice {
        let id: String
        let name: String
        let isCurrent: Bool
    }

    private static let defaultSize = NSSize(width: 480, height: 270)
    private static let minWidth: CGFloat = 200

    /// The cameras to offer in the control bar, read when it opens its menu.
    var cameras: () -> [CameraChoice] = { [] }
    var onChooseCamera: (String) -> Void = { _ in }
    var onToggleMirror: () -> Void = {}
    /// Puts the window back where it first opens, after `resetSize()`.
    var onResetFrame: () -> Void = {}

    private let container = HoverView()
    /// Layer-hosting view for the preview; the placeholder, denied note and controls are its siblings.
    private let previewView = NSView()
    private let previewLayer: AVCaptureVideoPreviewLayer
    private let placeholder = NSImageView()
    private let deniedView = NSStackView()
    private let controls = ControlBar()
    private var hideTimer: Timer?
    private var sessionObserver: NSObjectProtocol?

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

        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.black.cgColor
        contentView = container

        placeholder.image = Self.lensImage
        placeholder.imageScaling = .scaleProportionallyUpOrDown
        placeholder.alphaValue = 0.55
        add(placeholder, centered: true)
        NSLayoutConstraint.activate([
            placeholder.widthAnchor.constraint(equalToConstant: 72),
            placeholder.heightAnchor.constraint(equalToConstant: 72),
        ])

        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.opacity = 0
        previewView.wantsLayer = true
        previewView.layer = previewLayer
        previewView.frame = container.bounds
        previewView.autoresizingMask = [.width, .height]
        container.addSubview(previewView)

        setUpDeniedView()
        add(deniedView, centered: true)
        NSLayoutConstraint.activate([
            deniedView.widthAnchor.constraint(lessThanOrEqualTo: container.widthAnchor, constant: -32),
        ])

        controls.alphaValue = 0
        controls.cameraButton.target = self
        controls.cameraButton.action = #selector(showCameraMenu(_:))
        controls.mirrorButton.target = self
        controls.mirrorButton.action = #selector(toggleMirror)
        controls.resetButton.target = self
        controls.resetButton.action = #selector(resetFrame)
        controls.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(controls)
        NSLayoutConstraint.activate([
            controls.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            controls.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12),
            controls.widthAnchor.constraint(lessThanOrEqualTo: container.widthAnchor, constant: -24),
        ])

        container.onPointer = { [weak self] inside in self?.pointerMoved(inside: inside) }
        // The picture fades in once the camera delivers it, over the lens placeholder.
        sessionObserver = NotificationCenter.default.addObserver(forName: AVCaptureSession.didStartRunningNotification,
                                                                 object: session, queue: .main) { [weak self] _ in
            self?.fadePreview(in: true)
        }
        updateControls()
    }

    deinit {
        if let sessionObserver { NotificationCenter.default.removeObserver(sessionObserver) }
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

    override func close() {
        super.close()
        // Next time the window opens, the lens shows again until the camera runs.
        fadePreview(in: false)
        hideControls()
    }

    var isMirrored = true {
        didSet {
            applyMirroring()
            updateControls()
        }
    }

    var showsAccessDenied = false {
        didSet {
            deniedView.isHidden = !showsAccessDenied
            placeholder.isHidden = showsAccessDenied
            controls.isHidden = showsAccessDenied
        }
    }

    /// Call once the session has its input, so the preview's connection exists.
    func applyMirroring() {
        guard let connection = previewLayer.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = isMirrored
    }

    /// Keeps the window at the camera's aspect ratio.
    func fit(to device: AVCaptureDevice) {
        updateControls()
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

    /// The default width, at the camera's aspect ratio.
    func resetSize() {
        let aspect = contentAspectRatio.width > 0 ? contentAspectRatio : Self.defaultSize
        setContentSize(NSSize(width: Self.defaultSize.width, height: Self.defaultSize.width * aspect.height / aspect.width))
    }

    // MARK: - Controls

    private func updateControls() {
        controls.setCamera(cameras().first(where: \.isCurrent)?.name ?? "Camera")
        controls.setMirrored(isMirrored)
    }

    /// Shows the controls while the pointer moves over the window; they hide after it rests a moment or leaves.
    private func pointerMoved(inside: Bool) {
        guard inside, !showsAccessDenied else {
            hideControls()
            return
        }
        if controls.alphaValue < 1 {
            updateControls()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.15; controls.animator().alphaValue = 1 }
        }
        hideTimer?.invalidate()
        let timer = Timer(timeInterval: 2.5, repeats: false) { [weak self] _ in
            guard let self else { return }
            // Kept while the pointer rests on the bar itself.
            let point = controls.convert(mouseLocationOutsideOfEventStream, from: nil)
            if controls.bounds.contains(point) { pointerMoved(inside: true) } else { hideControls() }
        }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    private func hideControls() {
        hideTimer?.invalidate()
        hideTimer = nil
        NSAnimationContext.runAnimationGroup { $0.duration = 0.3; controls.animator().alphaValue = 0 }
    }

    @objc private func showCameraMenu(_ sender: NSButton) {
        let menu = NSMenu()
        for camera in cameras() {
            let item = NSMenuItem(title: camera.name, action: #selector(chooseCamera(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = camera.id
            item.state = camera.isCurrent ? .on : .off
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func chooseCamera(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        onChooseCamera(id)
        updateControls()
    }

    @objc private func toggleMirror() {
        onToggleMirror()
    }

    @objc private func resetFrame() {
        resetSize()
        onResetFrame()
    }

    // MARK: - Setup

    private func fadePreview(in visible: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(visible ? 0.4 : 0)
        previewLayer.opacity = visible ? 1 : 0
        CATransaction.commit()
    }

    private func add(_ view: NSView, centered: Bool) {
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            view.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])
    }

    private func setUpDeniedView() {
        let symbol = NSImageView()
        symbol.image = NSImage(systemSymbolName: "video.slash.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 30, weight: .regular))
        symbol.contentTintColor = NSColor(white: 1, alpha: 0.7)
        let title = NSTextField(labelWithString: "Camera access is off")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.textColor = .white
        let detail = NSTextField(wrappingLabelWithString: "Allow CameraPeek in Privacy & Security to see the camera here.")
        detail.alignment = .center
        detail.font = .systemFont(ofSize: 12)
        detail.textColor = NSColor(white: 1, alpha: 0.6)
        let button = NSButton(title: "Open Camera Settings…", target: self, action: #selector(openCameraSettings))
        button.bezelStyle = .push
        button.keyEquivalent = "\r"
        deniedView.orientation = .vertical
        deniedView.alignment = .centerX
        deniedView.spacing = 8
        [symbol, title, detail].forEach(deniedView.addArrangedSubview)
        deniedView.setCustomSpacing(14, after: detail)
        deniedView.addArrangedSubview(button)
        deniedView.isHidden = true
    }

    /// The app icon's lens, as the placeholder.
    private static let lensImage = NSImage(size: NSSize(width: 144, height: 144), flipped: false) { _ in
        let transform = NSAffineTransform()
        transform.translateX(by: 72, yBy: 72)
        transform.scale(by: 64 / LensArt.radius)
        transform.translateX(by: -LensArt.center.x, yBy: -LensArt.center.y)
        transform.concat()
        LensArt.draw(shadow: false)
        return true
    }

    @objc private func openCameraSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
    }
}

/// Window content that reports whether the pointer is over it, also while the panel is not key.
private final class HoverView: NSView {
    var onPointer: ((Bool) -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onPointer?(true) }
    override func mouseMoved(with event: NSEvent) { onPointer?(true) }
    override func mouseExited(with event: NSEvent) { onPointer?(false) }
}

/// Glass capsule over the bottom of the picture: the current camera, which opens a menu of cameras, and Mirror.
private final class ControlBar: NSView {
    let cameraButton = NSButton()
    let mirrorButton = NSButton()
    let resetButton = NSButton()

    init() {
        super.init(frame: .zero)
        let background: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 17
            background = glass
        } else {
            let effect = NSVisualEffectView()
            effect.material = .hudWindow
            effect.blendingMode = .withinWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = 17
            background = effect
        }
        background.translatesAutoresizingMaskIntoConstraints = false
        addSubview(background)
        appearance = NSAppearance(named: .darkAqua)

        for button in [cameraButton, mirrorButton, resetButton] {
            button.isBordered = false
            button.bezelStyle = .regularSquare
            button.contentTintColor = .white
            button.imageScaling = .scaleNone
        }
        cameraButton.image = NSImage(systemSymbolName: "video.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .medium))
        cameraButton.imagePosition = .imageLeading
        cameraButton.imageHugsTitle = true
        cameraButton.lineBreakMode = .byTruncatingTail
        cameraButton.toolTip = "Choose the camera"
        cameraButton.setContentCompressionResistancePriority(.init(740), for: .horizontal)
        mirrorButton.image = NSImage(systemSymbolName: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill",
                                     accessibilityDescription: "Mirror")?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        mirrorButton.toolTip = "Mirror"
        resetButton.image = NSImage(systemSymbolName: "arrow.counterclockwise", accessibilityDescription: "Reset Position and Size")?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        resetButton.contentTintColor = NSColor(white: 1, alpha: 0.75)
        resetButton.toolTip = "Reset Position and Size"

        let divider = NSBox()
        divider.boxType = .custom
        divider.borderWidth = 0
        divider.fillColor = NSColor(white: 1, alpha: 0.25)

        let stack = NSStackView(views: [cameraButton, divider, mirrorButton, resetButton])
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 14, bottom: 0, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            background.leadingAnchor.constraint(equalTo: leadingAnchor),
            background.trailingAnchor.constraint(equalTo: trailingAnchor),
            background.topAnchor.constraint(equalTo: topAnchor),
            background.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 34),
            divider.widthAnchor.constraint(equalToConstant: 1),
            divider.heightAnchor.constraint(equalToConstant: 16),
            mirrorButton.widthAnchor.constraint(equalToConstant: 24),
            resetButton.widthAnchor.constraint(equalToConstant: 24),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The camera's name, with a chevron since it opens a menu.
    func setCamera(_ name: String) {
        let title = NSMutableAttributedString(string: " " + name + "  ", attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
        ])
        let chevron = NSTextAttachment()
        chevron.image = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold))
            .flatMap { $0.tinted(NSColor(white: 1, alpha: 0.6)) }
        title.append(NSAttributedString(attachment: chevron))
        cameraButton.attributedTitle = title
    }

    /// Accent-colored while mirroring.
    func setMirrored(_ mirrored: Bool) {
        mirrorButton.contentTintColor = mirrored ? .controlAccentColor : NSColor(white: 1, alpha: 0.75)
        mirrorButton.toolTip = mirrored ? "Mirror: on" : "Mirror: off"
    }
}

private extension NSImage {
    /// A copy of a template image drawn in `color`, for places that ignore the tint (text attachments).
    func tinted(_ color: NSColor) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            self.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
