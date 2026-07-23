import AppKit
import IMECursorCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    var configStore: ConfigStore!
    var config: AppConfig!
    private var status: StatusItemController!
    private var inputMonitor: InputSourceMonitor!
    private var inputSwitcher: InputSourceSwitcher!
    private var badge: BadgePanelController!
    private var tracker: CursorTracker!
    private var hotkey: HotKeyManager!
    private var sounds: SoundPlayer!
    private var settings: SettingsWindowController!
    private var badgeVisible: Bool = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 1. Config first — every other collaborator reads from it.
        configStore = ConfigStore(defaults: .standard)
        config = configStore.load()

        NSLog("[Remote-bug] launched")

        if config.launchAtLogin { LoginItem.setEnabled(true) }

        // 2. Construct collaborators (locals; retained via property assignment below).
        let monitor = InputSourceMonitor()
        let switcher = InputSourceSwitcher()
        let badge = BadgePanelController()
        let tracker = CursorTracker(panel: badge)
        let status = StatusItemController()
        sounds = SoundPlayer(config: config)
        settings = SettingsWindowController(config: config)

        // 3. Retain collaborator references BEFORE installing any closure that
        //    captures `self.X` and BEFORE `monitor.start()`, which fires
        //    `onChange(current)` synchronously and dereferences self.badge /
        //    self.status / self.sounds. (Init-order crash guard — do not regress.)
        self.inputMonitor = monitor
        self.inputSwitcher = switcher
        self.badge = badge
        self.tracker = tracker
        self.status = status

        // 4. Badge: initial render + visibility + click-to-toggle-한영.
        badgeVisible = config.showBadge
        badge.update(kind: monitor.current)
        badge.setVisible(badgeVisible)
        badge.onClick = { [weak self] in self?.inputSwitcher.toggle() }
        tracker.start()

        // 5. Menu-bar status item: initial render + menu wiring.
        status.update(kind: monitor.current)
        status.onToggleBadge  = { [weak self] in self?.toggleBadgeVisibility() }
        status.onToggleInput  = { [weak self] in self?.inputSwitcher.toggle() }
        status.onToggleSound  = { [weak self] in self?.toggleSounds() }
        status.onShowSettings = { [weak self] in self?.settings.show() }

        // 6. Settings: onSave persists config + sounds + badge + LoginItem.
        settings.onSave = { [weak self] newConfig in
            guard let self else { return }
            self.config = newConfig
            self.configStore.save(newConfig)
            self.sounds.updateConfig(newConfig)
            self.badge.setVisible(newConfig.showBadge)
            self.badgeVisible = newConfig.showBadge
            LoginItem.setEnabled(newConfig.launchAtLogin)
        }

        // 7. THE single onChange pipeline — badge + status + sound.
        //    Tasks 7/9/10 each reassigned this closure; this is the final,
        //    complete form. Do not duplicate it anywhere else.
        monitor.onChange = { [weak self] kind in
            NSLog("[Remote-bug] input source -> \(kind.rawValue)")
            self?.badge.update(kind: kind)
            self?.status.update(kind: kind)
            self?.sounds.play(for: kind)
        }
        monitor.start()

        // 8. Global hotkey ⌃⌥K toggles badge visibility.
        let hotkey = HotKeyManager()
        hotkey.onTrigger = { [weak self] in self?.toggleBadgeVisibility() }
        hotkey.register(keyCode: config.hotKeyCode, modifiers: config.hotKeyModifiers)
        self.hotkey = hotkey
    }

    func toggleBadgeVisibility() {
        badgeVisible.toggle()
        badge.setVisible(badgeVisible)
        config.showBadge = badgeVisible
        configStore.save(config)
        NSLog("[Remote-bug] badge visible=\(badgeVisible)")
    }

    private func toggleSounds() {
        config.playSounds.toggle()
        configStore.save(config)
        sounds.updateConfig(config)
    }
}
