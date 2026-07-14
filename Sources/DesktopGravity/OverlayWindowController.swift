import AppKit
import SpriteKit

final class OverlayWindowController: NSWindowController {
    init(icons: [DesktopIconInfo], screen: NSScreen) {
        let frame = screen.frame
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.isReleasedWhenClosed = false

        let skView = SKView(frame: NSRect(origin: .zero, size: frame.size))
        skView.allowsTransparency = true
        skView.ignoresSiblingOrder = true
        #if DEBUG
        skView.showsFPS = false
        skView.showsNodeCount = false
        #endif

        let scene = GravityScene(size: frame.size)
        scene.scaleMode = .resizeFill
        scene.backgroundColor = .clear

        // Keep the floor above the Dock and the ceiling below the menu bar, in local
        // (window/scene) coordinates, so icons don't fall behind/into the Dock.
        let visible = screen.visibleFrame
        let floorY = visible.minY - frame.minY
        let ceilingY = visible.maxY - frame.minY
        scene.physicsBounds = CGRect(x: 0, y: floorY, width: frame.width, height: ceilingY - floorY)

        window.contentView = skView
        skView.presentScene(scene)

        super.init(window: window)

        scene.populate(with: icons)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Plain close() wasn't reliably tearing this window down (a borderless, custom
    /// window-level, all-spaces window doesn't behave like a normal document window) --
    /// it stayed visible on screen even after `overlay = nil`, silently piling a second
    /// dropped state on top of the next one. orderOut(nil) unconditionally removes it from
    /// the screen; clearing the content view stops SpriteKit from still rendering/ticking.
    func dismiss() {
        window?.orderOut(nil)
        window?.contentView = nil
        close()
    }
}
