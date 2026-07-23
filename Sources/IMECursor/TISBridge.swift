import Carbon
import IMECursorCore

enum TISBridge {
    static func currentDescriptor() -> InputSourceDescriptor? {
        // TISCopyCurrentKeyboardLayoutInputSource() returns the underlying keyboard
        // layout, which does NOT reflect the active input-method mode on this Mac
        // (Gureum is a TISTypeKeyboardInputMode riding on top of ABC). Scanning the
        // enabled list for the source marked IsSelected returns the source the user
        // actually sees selected in the macOS menubar.
        guard let unmanaged = TISCreateInputSourceList(nil, false) else { return nil }
        let list = unmanaged.takeRetainedValue() as? [TISInputSource] ?? []
        guard let selected = list.first(where: { isSelected($0) }) else { return nil }
        return descriptor(selected)
    }

    static func enabledDescriptors() -> [InputSourceDescriptor] {
        guard let unmanaged = TISCreateInputSourceList(nil, false) else { return [] }
        let list = unmanaged.takeRetainedValue() as? [TISInputSource] ?? []
        // Keep only real, selectable keyboard input sources:
        //  - IsSelectCapable == true: excludes mode-wrapper entries such as
        //    org.youknowone.inputmethod.Korean (TISSelectInputSource returns
        //    paramErr/-50 for those).
        //  - category == keyboard: excludes palette sources (CharacterPalette,
        //    50onPalette) which are ASCII-capable + English-tagged and would
        //    otherwise be picked by InputSourcePolicy as the English target.
        return list
            .filter { isSelectCapable($0) && isKeyboardInputSource($0) }
            .compactMap { descriptor($0) }
    }

    static func selectSource(id: String) -> OSStatus {
        guard let unmanaged = TISCreateInputSourceList(nil, false) else { return -1 }
        let list = unmanaged.takeRetainedValue() as? [TISInputSource] ?? []
        guard let target = list.first(where: {
            isSelectCapable($0) && isKeyboardInputSource($0) && descriptor($0)?.id == id
        }) else { return -2 }
        return TISSelectInputSource(target)
    }

    private static func descriptor(_ source: TISInputSource) -> InputSourceDescriptor? {
        let id = stringProperty(source, kTISPropertyInputSourceID)
        let langs = arrayProperty(source, kTISPropertyInputSourceLanguages)
        let ascii = boolProperty(source, kTISPropertyInputSourceIsASCIICapable)
        guard let id else { return nil }
        return InputSourceDescriptor(id: id, languages: langs, isASCIICapable: ascii)
    }

    private static func isSelected(_ s: TISInputSource) -> Bool {
        guard let ptr = TISGetInputSourceProperty(s, kTISPropertyInputSourceIsSelected) else { return false }
        return (Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue() as? Bool) ?? false
    }
    private static func isSelectCapable(_ s: TISInputSource) -> Bool {
        guard let ptr = TISGetInputSourceProperty(s, kTISPropertyInputSourceIsSelectCapable) else { return false }
        return (Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue() as? Bool) ?? false
    }
    private static func isKeyboardInputSource(_ s: TISInputSource) -> Bool {
        guard let ptr = TISGetInputSourceProperty(s, kTISPropertyInputSourceCategory) else { return false }
        let category = Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue()
        return category == kTISCategoryKeyboardInputSource
    }

    private static func stringProperty(_ s: TISInputSource, _ key: CFString) -> String? {
        guard let ptr = TISGetInputSourceProperty(s, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }
    private static func arrayProperty(_ s: TISInputSource, _ key: CFString) -> [String] {
        guard let ptr = TISGetInputSourceProperty(s, key) else { return [] }
        return (Unmanaged<CFArray>.fromOpaque(ptr).takeUnretainedValue() as? [String]) ?? []
    }
    private static func boolProperty(_ s: TISInputSource, _ key: CFString) -> Bool {
        guard let ptr = TISGetInputSourceProperty(s, key) else { return false }
        return (Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue() as? Bool) ?? false
    }
}
