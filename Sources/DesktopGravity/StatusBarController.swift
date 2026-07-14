import AppKit

final class StatusBarController: NSObject {
    private let statusItem: NSStatusItem
    private let onDrop: () -> Void
    private let onRestore: () -> Void
    private let onQuit: () -> Void

    init(onDrop: @escaping () -> Void, onRestore: @escaping () -> Void, onQuit: @escaping () -> Void) {
        self.onDrop = onDrop
        self.onRestore = onRestore
        self.onQuit = onQuit
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        super.init()

        statusItem.button?.title = "🫳"

        let menu = NSMenu()
        menu.addItem(withTitle: "Drop Desktop", action: #selector(dropAction), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Restore Desktop", action: #selector(restoreAction), keyEquivalent: "").target = self
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Quit", action: #selector(quitAction), keyEquivalent: "q").target = self
        statusItem.menu = menu
    }

    @objc private func dropAction() { onDrop() }
    @objc private func restoreAction() { onRestore() }
    @objc private func quitAction() { onQuit() }
}
