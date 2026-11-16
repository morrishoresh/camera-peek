import AppKit

/// Menu-bar icon: the app icon's lens in shades of the menu bar's text color, like system icons.
enum LensIcon {
    private static let size: CGFloat = 18
    /// About the height of other menu-bar icons.
    private static let diameter: CGFloat = 14

    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            let transform = NSAffineTransform()
            transform.translateX(by: size / 2, yBy: size / 2)
            transform.scale(by: diameter / (2 * LensArt.radius))
            transform.translateX(by: -LensArt.center.x, yBy: -LensArt.center.y)
            transform.concat()
            LensArt.drawTemplate()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "CameraPeek"
        return image
    }()
}
