import AppKit
import AVFoundation
import ServiceManagement

/// Menu-bar icon: a click opens or closes the camera window; a right-click (or ⌃-click) opens the menu.
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private static let cameraKey = "camera"
    private static let mirrorKey = "mirror"
    private static let frameName = "CameraWindow"
    /// Gap between the menu bar and a window opened for the first time.
    private static let menuBarGap: CGFloat = 8

    private var statusItem: NSStatusItem!
    private let camera = Camera()
    private lazy var window: CameraWindow = {
        let window = CameraWindow(session: camera.session)
        window.delegate = self
        window.isMirrored = UserDefaults.standard.bool(forKey: Self.mirrorKey)
        window.cameras = { [unowned self] in
            let current = currentDevice?.uniqueID
            return Camera.devices.map { .init(id: $0.uniqueID, name: $0.localizedName, isCurrent: $0.uniqueID == current) }
        }
        window.onChooseCamera = { [unowned self] in chooseCamera(id: $0) }
        window.onToggleMirror = { [unowned self] in toggleMirror() }
        window.onResetFrame = { [unowned self] in placeBelowStatusItem(self.window) }
        return window
    }()
    private var isWindowPlaced = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [Self.mirrorKey: true])
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusItemClicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateIcon(isOpen: false)
    }

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            toggleWindow()
        }
    }

    private func toggleWindow() {
        if window.isVisible {
            window.close()
        } else {
            openWindow()
        }
    }

    private func openWindow() {
        if !isWindowPlaced {
            // The first time, the window opens below the icon; after that, where it was last.
            if !window.setFrameUsingName(Self.frameName) { placeBelowStatusItem(window) }
            window.setFrameAutosaveName(Self.frameName)
            isWindowPlaced = true
        }
        window.orderFrontRegardless()
        window.makeKey()
        updateIcon(isOpen: true)
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async { [self] in
                    guard window.isVisible else { return }
                    if granted { startCamera() } else { window.showsAccessDenied = true }
                }
            }
        default:
            window.showsAccessDenied = true
        }
    }

    private func startCamera() {
        window.showsAccessDenied = false
        guard let device = Camera.device(id: UserDefaults.standard.string(forKey: Self.cameraKey)) else { return }
        if camera.device != device {
            camera.use(device) { [self] in
                window.applyMirroring()
                window.fit(to: device)
            }
        }
        camera.start()
    }

    func windowWillClose(_ notification: Notification) {
        camera.stop()
        updateIcon(isOpen: false)
    }

    /// While the window is open, the icon is highlighted, like a menu-bar item whose menu is open.
    private func updateIcon(isOpen: Bool) {
        statusItem.button?.image = LensIcon.image
        // After the click that called this, the button clears its own highlight; set it after that.
        DispatchQueue.main.async { [self] in statusItem.button?.highlight(isOpen) }
    }

    private func placeBelowStatusItem(_ window: NSWindow) {
        guard let iconFrame = statusItem.button?.window?.frame,
              let screen = statusItem.button?.window?.screen ?? NSScreen.main else { return }
        let size = window.frame.size
        let visible = screen.visibleFrame
        let x = min(max(iconFrame.midX - size.width / 2, visible.minX), visible.maxX - size.width)
        window.setFrameOrigin(NSPoint(x: x, y: visible.maxY - size.height - Self.menuBarGap))
    }

    private func showMenu() {
        let menu = NSMenu()
        let open = NSMenuItem(title: window.isVisible ? "Close Camera" : "Open Camera", action: #selector(toggleFromMenu), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())
        let current = currentDevice
        for device in Camera.devices {
            let item = NSMenuItem(title: device.localizedName, action: #selector(chooseCamera(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = device.uniqueID
            item.state = device.uniqueID == current?.uniqueID ? .on : .off
            menu.addItem(item)
        }
        let mirror = NSMenuItem(title: "Mirror", action: #selector(toggleMirror), keyEquivalent: "")
        mirror.target = self
        mirror.state = UserDefaults.standard.bool(forKey: Self.mirrorKey) ? .on : .off
        menu.addItem(.separator())
        menu.addItem(mirror)
        menu.addItem(.separator())
        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit CameraPeek", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        // Shown once for this click; a left-click still toggles the window.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleFromMenu() { toggleWindow() }

    /// The camera in use, or the one that will be used when the window opens.
    private var currentDevice: AVCaptureDevice? {
        camera.device ?? Camera.device(id: UserDefaults.standard.string(forKey: Self.cameraKey))
    }

    @objc private func chooseCamera(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        chooseCamera(id: id)
    }

    private func chooseCamera(id: String) {
        guard let device = Camera.device(id: id) else { return }
        UserDefaults.standard.set(id, forKey: Self.cameraKey)
        guard window.isVisible, AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        camera.use(device) { [self] in
            window.applyMirroring()
            window.fit(to: device)
        }
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc private func toggleMirror() {
        let mirrored = !UserDefaults.standard.bool(forKey: Self.mirrorKey)
        UserDefaults.standard.set(mirrored, forKey: Self.mirrorKey)
        window.isMirrored = mirrored
    }
}
