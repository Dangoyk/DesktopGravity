import AppKit

// stdout is fully-buffered (not line-buffered) once redirected to a file/pipe instead of a
// tty, which delays our diagnostic print()s until the buffer fills or the process exits.
setvbuf(stdout, nil, _IONBF, 0)

// Safety net: if the process is killed (Ctrl-C, `kill`, crash during dev iteration)
// instead of quit via the menu, make sure real Finder desktop icons come back.
signal(SIGINT, SIG_IGN)
signal(SIGTERM, SIG_IGN)
signal(SIGUSR1, SIG_IGN)
signal(SIGUSR2, SIG_IGN)

let sigintSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sigintSource.setEventHandler {
    if AppDelegate.isDesktopDropped { FinderDesktopToggle.showDesktopIcons() }
    exit(0)
}
sigintSource.resume()

let sigtermSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
sigtermSource.setEventHandler {
    if AppDelegate.isDesktopDropped { FinderDesktopToggle.showDesktopIcons() }
    exit(0)
}
sigtermSource.resume()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)

// Debug hooks: `kill -USR1 <pid>` triggers Drop Desktop, `kill -USR2 <pid>` triggers Restore,
// so this can be driven and inspected without clicking the menu bar item.
let sigusr1Source = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
sigusr1Source.setEventHandler {
    print("[DesktopGravity] SIGUSR1 received -> debugDrop()")
    AppDelegate.shared?.debugDrop()
}
sigusr1Source.resume()

let sigusr2Source = DispatchSource.makeSignalSource(signal: SIGUSR2, queue: .main)
sigusr2Source.setEventHandler {
    print("[DesktopGravity] SIGUSR2 received -> debugRestore()")
    AppDelegate.shared?.debugRestore()
}
sigusr2Source.resume()

app.run()
