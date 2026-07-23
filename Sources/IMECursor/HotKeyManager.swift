import Carbon

final class HotKeyManager {
    var onTrigger: (() -> Void)?
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    func register(keyCode: UInt32, modifiers: UInt32) {
        unregister()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let me = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            me.onTrigger?()
            return noErr
        }, 1, &spec, selfPtr, &handlerRef)

        let hotKeyId = EventHotKeyID(signature: OSType(0x494D4563), id: UInt32(1))  // 'IMEc'
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyId,
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        NSLog("[Remote-bug] hotkey register status=\(status)")
    }

    func unregister() {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref); hotKeyRef = nil }
        if let ref = handlerRef { RemoveEventHandler(ref); handlerRef = nil }
    }

    deinit { unregister() }
}
