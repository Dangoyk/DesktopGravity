import Foundation

enum FinderDesktopToggle {
    static func hideDesktopIcons() {
        runDefaultsWrite(false)
        restartFinder()
    }

    static func showDesktopIcons() {
        runDefaultsWrite(true)
        restartFinder()
    }

    private static func runDefaultsWrite(_ value: Bool) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = ["write", "com.apple.finder", "CreateDesktop", "-bool", value ? "true" : "false"]
        try? process.run()
        process.waitUntilExit()
    }

    private static func restartFinder() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        process.arguments = ["Finder"]
        try? process.run()
        process.waitUntilExit()
    }
}
