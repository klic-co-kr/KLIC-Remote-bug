import Carbon
import IMECursorCore

final class InputSourceMonitor {
    var onChange: ((ImeKind) -> Void)?
    private(set) var current: ImeKind = .english

    func start() {
        current = readCurrent()
        onChange?(current)
        let center = CFNotificationCenterGetDistributedCenter()
        let name = "com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged" as CFString
        // observer self pointer
        CFNotificationCenterAddObserver(
            center, Unmanaged.passUnretained(self).toOpaque(), { _, observer, _, _, _ in
                guard let observer else { return }
                let me = Unmanaged<InputSourceMonitor>.fromOpaque(observer).takeUnretainedValue()
                let next = me.readCurrent()
                if next != me.current {
                    me.current = next
                    me.onChange?(next)
                }
            },
            name, nil, .deliverImmediately)
    }

    func stop() {
        CFNotificationCenterRemoveEveryObserver(
            CFNotificationCenterGetDistributedCenter(),
            Unmanaged.passUnretained(self).toOpaque())
    }

    func readCurrent() -> ImeKind {
        guard let desc = TISBridge.currentDescriptor() else { return .english }
        return ImeKind(languages: desc.languages)
    }
}
