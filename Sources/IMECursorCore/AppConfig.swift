import Foundation

public struct AppConfig: Equatable {
    public var showBadge: Bool
    public var showEnglish: Bool
    public var showKorean: Bool
    public var showJapanese: Bool
    public var playSounds: Bool
    public var playEnglishSound: Bool
    public var playKoreanSound: Bool
    public var playJapaneseSound: Bool
    public var showTrayState: Bool
    public var hotKeyCode: UInt32
    public var hotKeyModifiers: UInt32
    public var launchAtLogin: Bool

    public static var defaults: AppConfig {
        AppConfig(
            showBadge: true,
            showEnglish: true, showKorean: true, showJapanese: true,
            playSounds: true,
            playEnglishSound: true, playKoreanSound: true, playJapaneseSound: true,
            showTrayState: true,
            hotKeyCode: 40,
            hotKeyModifiers: 4096 | 2048,
            launchAtLogin: false
        )
    }
}

public final class ConfigStore {
    private let defaults: UserDefaults
    public init(defaults: UserDefaults) {
        self.defaults = defaults
        defaults.register(defaults: [
            "imecursor.showBadge": true,
            "imecursor.showEnglish": true,
            "imecursor.showKorean": true,
            "imecursor.showJapanese": true,
            "imecursor.playSounds": true,
            "imecursor.playEnglishSound": true,
            "imecursor.playKoreanSound": true,
            "imecursor.playJapaneseSound": true,
            "imecursor.showTrayState": true,
            "imecursor.hotKeyCode": 40,
            "imecursor.hotKeyModifiers": 4096 | 2048,
            "imecursor.launchAtLogin": false,
        ])
    }

    public func load() -> AppConfig {
        let d = defaults
        return AppConfig(
            showBadge: d.bool(forKey: "imecursor.showBadge"),
            showEnglish: d.bool(forKey: "imecursor.showEnglish"),
            showKorean: d.bool(forKey: "imecursor.showKorean"),
            showJapanese: d.bool(forKey: "imecursor.showJapanese"),
            playSounds: d.bool(forKey: "imecursor.playSounds"),
            playEnglishSound: d.bool(forKey: "imecursor.playEnglishSound"),
            playKoreanSound: d.bool(forKey: "imecursor.playKoreanSound"),
            playJapaneseSound: d.bool(forKey: "imecursor.playJapaneseSound"),
            showTrayState: d.bool(forKey: "imecursor.showTrayState"),
            hotKeyCode: UInt32(d.integer(forKey: "imecursor.hotKeyCode")),
            hotKeyModifiers: UInt32(d.integer(forKey: "imecursor.hotKeyModifiers")),
            launchAtLogin: d.bool(forKey: "imecursor.launchAtLogin")
        )
    }

    public func save(_ c: AppConfig) {
        defaults.set(c.showBadge, forKey: "imecursor.showBadge")
        defaults.set(c.showEnglish, forKey: "imecursor.showEnglish")
        defaults.set(c.showKorean, forKey: "imecursor.showKorean")
        defaults.set(c.showJapanese, forKey: "imecursor.showJapanese")
        defaults.set(c.playSounds, forKey: "imecursor.playSounds")
        defaults.set(c.playEnglishSound, forKey: "imecursor.playEnglishSound")
        defaults.set(c.playKoreanSound, forKey: "imecursor.playKoreanSound")
        defaults.set(c.playJapaneseSound, forKey: "imecursor.playJapaneseSound")
        defaults.set(c.showTrayState, forKey: "imecursor.showTrayState")
        defaults.set(Int(c.hotKeyCode), forKey: "imecursor.hotKeyCode")
        defaults.set(Int(c.hotKeyModifiers), forKey: "imecursor.hotKeyModifiers")
        defaults.set(c.launchAtLogin, forKey: "imecursor.launchAtLogin")
    }
}
