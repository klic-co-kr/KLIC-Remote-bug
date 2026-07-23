import AppKit

let lock = SingleInstance()
if !lock.acquire() {
    fputs("Remote-bug already running.\n", stderr)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
// Hold `lock` alive for the entire run loop. The flock(2) fd lives only as
// long as the SingleInstance object; if the optimizer were to release it the
// lock would drop and a second instance could start mid-run. withExtendedLifetime
// guarantees the fd survives until app.run() returns (process exit).
withExtendedLifetime(lock) {
    app.run()
}
