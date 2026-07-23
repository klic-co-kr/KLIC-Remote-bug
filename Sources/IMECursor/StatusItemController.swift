import AppKit
import IMECursorCore

final class StatusItemController {
    private let item: NSStatusItem
    private var lastKind: ImeKind = .english

    var onToggleInput: (() -> Void)?
    var onToggleBadge: (() -> Void)?
    var onToggleSound: (() -> Void)?
    var onShowSettings: (() -> Void)?

    init() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(click(_:))
        rebuildMenu()
    }

    func update(kind: ImeKind) {
        lastKind = kind
        item.button?.title = BadgeLabel.text(for: kind)
        item.button?.image = nil
    }

    @objc private func click(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.clickCount ?? 1 >= 2 {
            onToggleSound?()
        } else {
            rebuildMenu()
            item.menu?.popUp(positioning: nil, at: .zero, in: sender)
        }
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "배지 보이기/숨기기", action: #selector(doBadge), keyEquivalent: "").target = self
        menu.addItem(withTitle: "한영전환", action: #selector(doInput), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "소리 재생", action: #selector(doSound), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "설정", action: #selector(doSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "정보", action: #selector(doAbout), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(doQuit), keyEquivalent: "q").target = self
        item.menu = menu
    }

    @objc private func doBadge() { onToggleBadge?() }
    @objc private func doInput() { onToggleInput?() }
    @objc private func doSound() { onToggleSound?() }
    @objc private func doSettings() { onShowSettings?() }
    @objc private func doAbout() {
        let alert = NSAlert()
        alert.messageText = "Remote-bug"
        alert.informativeText = "macOS IME 커서 배지. ⌃⌥K: 배지 토글, 배지 클릭: 한영전환."
        alert.runModal()
    }
    @objc private func doQuit() { NSApp.terminate(nil) }
}
