import Carbon
import CoreGraphics
import ApplicationServices
import IMECursorCore

final class InputSourceSwitcher {
    private var rememberedEnglishID: String?

    /// Toggle Korean↔English.
    ///
    /// Neither `TISSelectInputSource` nor a synthetic ⌃Space CGEvent actually syncs
    /// the focused app's live input context on this machine — confirmed by testing
    /// the REAL physical ⌃Space shortcut directly: the menubar indicator flips but
    /// typed characters keep using the old source. This is an OS-level desync that
    /// specifically shows up in this Windows→Mac remote-desktop session (Apple has
    /// no plan to fix it), so no amount of tweaking how we synthesize the shortcut
    /// can work around it — we confirmed that across three different synthesis
    /// variants, all reproducing the identical symptom.
    ///
    /// The one thing that DOES reliably work is manually clicking the input-source
    /// icon in the menu bar. That's not a keyboard shortcut at all — it's SystemUIServer
    /// driving the TextInputMenuAgent status item through the same UI-click path a real
    /// mouse click takes, which forces the frontmost app to re-query its input context.
    /// So instead of simulating a keystroke, we drive that exact same UI path via
    /// System Events (Accessibility/AppleScript) — we click the menu the same way the
    /// user's mouse does.
    @discardableResult
    func toggle() -> ToggleDecision {
        let current = TISBridge.currentDescriptor()
        let currentIsKorean = current?.languages.contains("ko") ?? false
        // Profiled: opening this specific status-item menu (whether via AX, AppleScript,
        // or presumably a real physical click) costs ~1.5-1.7s on this machine every
        // time, seemingly inherent to TextInputMenuAgent building the menu — pre-warming
        // did not help, it's not a one-time cold-start cost we can front-load. Running it
        // synchronously on the caller's thread (badge click / hotkey handler, i.e. main
        // thread) froze the whole app — cursor tracking, badge redraw, everything — for
        // that entire ~1.6s. Dispatching it to a background queue keeps the app responsive;
        // InputSourceMonitor already listens for the real TISNotifySelectedKeyboardInputSourceChanged
        // notification and updates the badge independently once the switch actually lands,
        // so nothing here depends on this call finishing synchronously.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ok = self?.clickInputMenuItem() ?? false
            NSLog("[Remote-bug] menu-click toggle issued (was korean=\(currentIsKorean)) ok=\(ok)")
        }
        // Both call sites discard this return value already (badge state comes from
        // InputSourceMonitor's live notification, not from here) — this is just the
        // optimistic intended target.
        return currentIsKorean ? .select(id: "english") : .select(id: "korean")
    }

    /// Clicks the input-source menu bar item (opens it), finds which of the first two
    /// entries is currently ✓-marked, and clicks the OTHER one — exactly replicating a
    /// manual menu click. This app only toggles Korean⇄English, so a binary flip of the
    /// two top entries is all that's needed; deeper entries (separators, "Show Emoji &
    /// Symbols", etc.) are never touched.
    @discardableResult
    private func clickInputMenuItem() -> Bool {
        let source = """
        tell application "System Events"
            tell process "TextInputMenuAgent"
                click menu bar item 1 of menu bar 2
                delay 0.05
                set markedIndex to 0
                repeat with i from 1 to 2
                    set itm to menu item i of menu 1 of menu bar item 1 of menu bar 2
                    set markChar to value of attribute "AXMenuItemMarkChar" of itm
                    if markChar is not missing value then
                        set markedIndex to i
                    end if
                end repeat
                if markedIndex is 1 then
                    set targetIndex to 2
                else
                    set targetIndex to 1
                end if
                click menu item targetIndex of menu 1 of menu bar item 1 of menu bar 2
            end tell
        end tell
        """
        guard let script = NSAppleScript(source: source) else {
            NSLog("[Remote-bug] NSAppleScript init failed")
            return false
        }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        if let error {
            NSLog("[Remote-bug] input-menu click failed: \(error) — grant Automation permission for System Events in System Settings → Privacy & Security → Automation.")
            return false
        }
        return true
    }
}
