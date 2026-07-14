import SpriteKit
import AppKit

final class GravityScene: SKScene {
    /// Local-coordinate rect icons should physically settle within -- excludes the Dock
    /// (bottom) and menu bar (top) reservations so icons land above the Dock instead of
    /// falling behind/into it. Falls back to the full scene frame if left unset.
    var physicsBounds: CGRect = .zero

    private var draggedNode: IconNode?
    private var lastDragLocation: CGPoint = .zero
    private var lastDragTime: TimeInterval = 0
    private var dragVelocity: CGVector = .zero
    private var contextNode: IconNode?

    override func didMove(to view: SKView) {
        backgroundColor = .clear
        scaleMode = .resizeFill
        physicsWorld.gravity = CGVector(dx: 0, dy: -22)
        let bounds = physicsBounds.isEmpty ? frame : physicsBounds
        physicsBody = SKPhysicsBody(edgeLoopFrom: bounds)
        physicsBody?.friction = 0.6
    }

    func populate(with icons: [DesktopIconInfo]) {
        for info in icons {
            addChild(IconNode(info: info))
        }
    }

    private func iconNode(at point: CGPoint) -> IconNode? {
        for node in nodes(at: point) {
            if let iconNode = node as? IconNode { return iconNode }
            if let iconNode = node.parent as? IconNode { return iconNode }
        }
        return nil
    }

    // MARK: - Mouse handling

    override func mouseDown(with event: NSEvent) {
        let point = event.location(in: self)
        guard let node = iconNode(at: point) else { return }

        if event.clickCount >= 2 {
            NSWorkspace.shared.open(node.fileURL)
            return
        }

        draggedNode = node
        node.physicsBody?.velocity = .zero
        node.physicsBody?.angularVelocity = 0
        node.physicsBody?.affectedByGravity = false
        lastDragLocation = point
        lastDragTime = event.timestamp
        dragVelocity = .zero
    }

    override func mouseDragged(with event: NSEvent) {
        guard let node = draggedNode else { return }
        let point = event.location(in: self)
        let dt = max(event.timestamp - lastDragTime, 1.0 / 120.0)
        dragVelocity = CGVector(dx: (point.x - lastDragLocation.x) / CGFloat(dt),
                                 dy: (point.y - lastDragLocation.y) / CGFloat(dt))
        node.position = point
        lastDragLocation = point
        lastDragTime = event.timestamp
    }

    override func mouseUp(with event: NSEvent) {
        guard let node = draggedNode else { return }
        node.physicsBody?.affectedByGravity = true
        node.physicsBody?.velocity = dragVelocity
        draggedNode = nil
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = event.location(in: self)
        guard let node = iconNode(at: point), let view = self.view else { return }
        contextNode = node

        let menu = NSMenu()
        menu.addItem(withTitle: "Open", action: #selector(menuOpen), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Get Info", action: #selector(menuGetInfo), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Rename", action: #selector(menuRename), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Show in Finder", action: #selector(menuShowInFinder), keyEquivalent: "").target = self
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Move to Trash", action: #selector(menuTrash), keyEquivalent: "").target = self

        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    // MARK: - Context menu actions

    @objc private func menuOpen() {
        guard let node = contextNode else { return }
        NSWorkspace.shared.open(node.fileURL)
    }

    @objc private func menuGetInfo() {
        guard let node = contextNode else { return }
        let path = node.fileURL.path
        let script = "tell application \"Finder\" to open information window of (POSIX file \"\(path)\" as alias)"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        try? process.run()
    }

    @objc private func menuShowInFinder() {
        guard let node = contextNode else { return }
        NSWorkspace.shared.activateFileViewerSelecting([node.fileURL])
    }

    @objc private func menuRename() {
        guard let node = contextNode else { return }
        let alert = NSAlert()
        alert.messageText = "Rename"
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = node.fileURL.lastPathComponent
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let newName = field.stringValue
            guard !newName.isEmpty, newName != node.fileURL.lastPathComponent else { return }
            let newURL = node.fileURL.deletingLastPathComponent().appendingPathComponent(newName)
            do {
                try FileManager.default.moveItem(at: node.fileURL, to: newURL)
                node.updateName(newName, newURL: newURL)
            } catch {
                let errorAlert = NSAlert(error: error)
                errorAlert.runModal()
            }
        }
    }

    @objc private func menuTrash() {
        guard let node = contextNode else { return }
        try? FileManager.default.trashItem(at: node.fileURL, resultingItemURL: nil)
        node.removeFromParent()
    }
}
