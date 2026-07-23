import AppKit
import IMECursorCore

final class SettingsWindowController {
    private var config: AppConfig
    var onSave: ((AppConfig) -> Void)?
    private weak var window: NSWindow?
    // Parallel array of setters, rebuilt in `show()` alongside the checkboxes.
    // Index i corresponds to the checkbox with `btn.tag == i`.
    private var setters: [(Bool) -> Void] = []

    init(config: AppConfig) { self.config = config }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 360),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Remote-bug 설정"

        let view = NSStackView(frame: w.contentView!.bounds)
        view.orientation = .vertical
        view.alignment = .leading
        view.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        view.spacing = 10

        // Single source of truth: label, current value, and the closure that
        // mutates the corresponding config field. The tag assigned in
        // `enumerated()` below is the index into `setters`, so the label list,
        // the closure list, and the tag indices can never drift apart.
        let toggles: [(String, Bool, (Bool) -> Void)] = [
            ("배지 표시",        config.showBadge,         { [weak self] in self?.config.showBadge         = $0 }),
            ("영문 표시",        config.showEnglish,       { [weak self] in self?.config.showEnglish       = $0 }),
            ("한글 표시",        config.showKorean,        { [weak self] in self?.config.showKorean        = $0 }),
            ("일본어 표시",      config.showJapanese,      { [weak self] in self?.config.showJapanese      = $0 }),
            ("전체 소리",        config.playSounds,        { [weak self] in self?.config.playSounds        = $0 }),
            ("영문 전환음",      config.playEnglishSound,  { [weak self] in self?.config.playEnglishSound  = $0 }),
            ("한글 전환음",      config.playKoreanSound,   { [weak self] in self?.config.playKoreanSound   = $0 }),
            ("일본어 전환음",    config.playJapaneseSound, { [weak self] in self?.config.playJapaneseSound = $0 }),
            ("메뉴바 언어 표시", config.showTrayState,     { [weak self] in self?.config.showTrayState     = $0 }),
            ("로그인 시 실행",   config.launchAtLogin,     { [weak self] in self?.config.launchAtLogin     = $0 }),
        ]
        setters = toggles.map { $0.2 }

        for (i, item) in toggles.enumerated() {
            let btn = NSButton(checkboxWithTitle: item.0, target: self, action: #selector(toggle(_:)))
            btn.state = item.1 ? .on : .off
            btn.tag = i
            view.addArrangedSubview(btn)
        }

        let close = NSButton(title: "확인", target: self, action: #selector(saveAndClose))
        view.addArrangedSubview(close)

        w.contentView = view
        w.center()
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = w
    }

    @objc private func toggle(_ sender: NSButton) {
        let idx = Int(sender.tag)
        guard setters.indices.contains(idx) else { return }
        setters[idx](sender.state == .on)
    }

    @objc private func saveAndClose() {
        onSave?(config)
        window?.close()
    }
}
