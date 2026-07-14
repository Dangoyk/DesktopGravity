import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Read from the SIGINT/SIGTERM handlers in main.swift so an abrupt kill during
    /// dev iteration only restores Finder's real desktop icons if they were actually hidden.
    static var isDesktopDropped = false

    /// Set by main.swift so SIGUSR1/SIGUSR2 can drive Drop/Restore without clicking the
    /// menu bar item -- lets this be tested headlessly via `kill -USR1 <pid>`.
    static weak var shared: AppDelegate?

    private var statusBar: StatusBarController!
    private var overlay: OverlayWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        statusBar = StatusBarController(
            onDrop: { [weak self] in self?.dropDesktop() },
            onRestore: { [weak self] in self?.restoreDesktop() },
            onQuit: { [weak self] in self?.quit() }
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        if overlay != nil {
            FinderDesktopToggle.showDesktopIcons()
        }
    }

    func debugDrop() { dropDesktop() }
    func debugRestore() { restoreDesktop() }

    private func dropDesktop() {
        guard overlay == nil else { return }
        guard let screen = NSScreen.main else { return }

        let icons = FinderIconReader.scanDesktop(screen: screen)
        FinderDesktopToggle.hideDesktopIcons()

        let controller = OverlayWindowController(icons: icons, screen: screen)
        controller.showWindow(nil)
        overlay = controller
        Self.isDesktopDropped = true
    }

    private func restoreDesktop() {
        guard overlay != nil else { return }
        overlay?.dismiss()
        overlay = nil
        FinderDesktopToggle.showDesktopIcons()
        Self.isDesktopDropped = false
    }

    private func quit() {
        restoreDesktop()
        NSApp.terminate(nil)
    }
}
